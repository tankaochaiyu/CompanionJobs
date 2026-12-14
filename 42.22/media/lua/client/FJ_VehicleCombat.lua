--[[--------------------------------------------------------------------------
    Companion Jobs - 車上開窗 / 開槍（client）

    Bandits 的 OnZombieUpdate 對坐車的 bandit 直接 return（只維持外觀），
    所以原版同伴在車裡完全不會戰鬥。這裡自己驅動一個輕量戰鬥迴圈：
      * 乘客座（1 號座及以後）發現 20 格內敵人 -> 開啟該座車窗
      * 有槍有彈就朝最近目標射擊（復刻 Bandits 的槍口火焰/拋射物/彈道結算）
      * 彈匣打空自動換彈，沒槍/沒彈則隔一段時間提醒一次
      * 敵人清空後把窗關回去
    只在「跟隨我」的友軍身上生效，幹活中的同伴不會跑回車裡。
--------------------------------------------------------------------------]]

FJ = FJ or {}
FJ.Vehicle = FJ.Vehicle or {}
FJ.Vehicle.Combat = FJ.Vehicle.Combat or {}

local C = FJ.Vehicle.Combat
C.RANGE = 20          -- 發現敵人的半徑
C.KEEP_RANGE = 26     -- 超過這個距離就收槍關窗
C.ENABLED = true

local function isFriendly(brain)
    return brain and not brain.hostile and not brain.hostileP
end

local function windowPart(vehicle, bandit)
    local ok, part = pcall(function() return vehicle:getClosestWindow(bandit) end)
    if not ok or not part then return nil end
    return part
end

function C.SetWindow(bandit, vehicle, open)
    local fj = FJ.Get(bandit)
    if not fj then return end
    local part = windowPart(vehicle, bandit)
    if not part then return end
    local ok, win = pcall(function() return part:getWindow() end)
    if not ok or not win then return end
    local isOpen = false
    pcall(function() isOpen = win:isOpen() end)
    if isOpen == open then
        fj.vehWindow = open
        return
    end
    pcall(function()
        win:setOpen(open)
        vehicle:transmitPartWindow(part)
    end)
    fj.vehWindow = open
end

--- 找最近的活殭屍（用車周圍快取，避免整張地圖掃描）
local function findTarget(bandit, range)
    if not BanditZombie or not BanditZombie.CacheLightZ then return nil end
    local bx, by = bandit:getX(), bandit:getY()
    local best, bestD = nil, range * range
    for id, data in pairs(BanditZombie.CacheLightZ) do
        local dx, dy = data.x - bx, data.y - by
        local d = dx * dx + dy * dy
        if d < bestD then
            local zombie = BanditZombie.Cache and BanditZombie.Cache[id]
            if zombie and zombie:isAlive() then
                best = zombie
                bestD = d
            end
        end
    end
    if not best then return nil end
    -- 車窗/車廂會擋視線：貼臉的目標直接算可見，遠的要 CanSee
    if bestD > 9 and bandit.CanSee and not bandit:CanSee(best) then return nil end
    return best
end

local function pickWeapon(brain)
    for _, slot in ipairs({ "primary", "secondary" }) do
        local w = brain.weapons and brain.weapons[slot]
        if w and w.name and not w.melee then
            local item
            local ok = pcall(function() item = BanditCompatibility.InstanceItem(w.name) end)
            if ok and item then
                local wt = WeaponType.getWeaponType(item)
                if wt == WeaponType.FIREARM or wt == WeaponType.HANDGUN then
                    local ready = (w.bulletsLeft or 0) > 0
                        or (w.type == "mag" and (w.magCount or 0) > 0)
                        or (w.type == "nomag" and (w.ammoCount or 0) > 0)
                    if ready then return slot, w, item end
                end
            end
        end
    end
end

local function reloadStep(weapon, item)
    -- 復刻 ZALoad/ZAUnload/onComplete 的賬面變化（車上不做換彈動畫）
    if weapon.type == "mag" then
        if weapon.clipIn and (weapon.bulletsLeft or 0) <= 0 then
            weapon.clipIn = false
            weapon.racked = false
            return true
        elseif not weapon.clipIn and (weapon.magCount or 0) > 0 then
            weapon.bulletsLeft = weapon.magSize or weapon.bulletsLeft
            weapon.magCount = (weapon.magCount or 0) - 1
            weapon.clipIn = true
            weapon.racked = false
            return true
        end
    elseif weapon.type == "nomag" and (weapon.ammoCount or 0) > 0 then
        local b = 1
        pcall(function()
            if item:isInsertAllBulletsReload() then b = weapon.ammoSize or 1 end
        end)
        b = math.min(b, weapon.ammoCount or 0)
        weapon.bulletsLeft = math.min(weapon.ammoSize or weapon.bulletsLeft + b, (weapon.bulletsLeft or 0) + b)
        weapon.ammoCount = (weapon.ammoCount or 0) - b
        weapon.racked = false
        return true
    end
    return false
end

local function fire(bandit, brain, weapon, item, enemy)
    local bx, by, bz = bandit:getX(), bandit:getY(), bandit:getZ()
    local ok, err = pcall(function()
        bandit:faceLocationF(enemy:getX(), enemy:getY())
        BanditCompatibility.StartMuzzleFlash(bandit)
        local projectiles = BanditUtils.GetProjectileCount(item:getWeaponReloadType())
        BanditProjectile.Add(brain.id, bx, by, bz, bandit:getDirectionAngle(), projectiles)

        local emitter = getWorld():getFreeEmitter(bx, by, bz)
        if emitter then emitter:playSound(item:getSwingSound()) end

        weapon.bulletsLeft = (weapon.bulletsLeft or 0) - 1
        if item:isRackAfterShoot() then weapon.racked = false end

        if BanditUtils.LineClear(bandit, enemy) then
            BanditUtils.ManageLineOfFire(bandit, math.floor(enemy:getX()), math.floor(enemy:getY()),
                math.floor(enemy:getZ()), item)
        end

        local wt = WeaponType.getWeaponType(item)
        if wt == WeaponType.HANDGUN then
            bandit:setBumpType(item:getRecoilDelay() >= 15 and "AttackHandgun" or "AttackHandgunSmall")
        else
            bandit:setBumpType(item:getRecoilDelay() >= 28 and "AttackRifle" or "AttackRifleSmall")
        end
    end)
    if not ok then FJ.Log("in-car fire failed: " .. tostring(err)) end
end

--- 對一個坐車的同伴跑一次戰鬥判斷
function C.SeatedThink(bandit)
    if not C.ENABLED then return end
    local vehicle = bandit:getVehicle()
    if not vehicle then return end

    local brain = BanditBrain.Get(bandit)
    if not isFriendly(brain) then return end

    local fj = FJ.Get(bandit)
    if not fj then return end
    if fj.job and fj.job ~= "follow" then return end

    local seat = vehicle:getSeat(bandit)
    if seat == nil or seat < 0 then return end
    if seat == 0 then return end -- 駕駛座不參與射擊，避免擋住玩家

    local target = findTarget(bandit, C.RANGE)
    if not target then
        if fj.vehWindow then C.SetWindow(bandit, vehicle, false) end
        return
    end

    C.SetWindow(bandit, vehicle, true)

    local slot, weapon, item = pickWeapon(brain)
    if not slot then
        FJ.Need(bandit, "ammo")
        return
    end

    local now = FJ.Now()
    if fj.vehNext and now < fj.vehNext then return end

    if (weapon.bulletsLeft or 0) <= 0 then
        if reloadStep(weapon, item) then
            fj.vehNext = now + 800
        else
            FJ.Need(bandit, "ammo")
        end
        return
    end

    if not weapon.racked then
        pcall(function()
            bandit:playSound(item:getRackSound())
            weapon.racked = true
        end)
        fj.vehNext = now + 400
        return
    end

    fire(bandit, brain, weapon, item, target)
    local delay = 0
    pcall(function() delay = item:getRecoilDelay() or 0 end)
    fj.vehNext = now + math.max(6, delay) / 45 * 1000
end

local ticks = 0

function C.OnTick()
    ticks = ticks + 1
    if ticks % 8 ~= 0 then return end
    if not BanditZombie or not BanditZombie.CacheLightB then return end
    for id, data in pairs(BanditZombie.CacheLightB) do
        local bandit = BanditZombie.Cache and BanditZombie.Cache[id]
        if bandit and bandit.getVehicle and bandit:getVehicle() then
            local ok, err = pcall(C.SeatedThink, bandit)
            if not ok then FJ.Log("SeatedThink error: " .. tostring(err)) end
        end
    end
end

function C.Install()
    if C.__installed then return end
    C.__installed = true
    Events.OnTick.Add(C.OnTick)
    FJ.Log("vehicle combat installed (in-car shooting/windows)")
end

C.Install()
