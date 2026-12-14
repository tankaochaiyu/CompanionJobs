--[[--------------------------------------------------------------------------
    Companion Jobs - 給 NPC 物品/武器（client）

    Bandits 的 AI 只認 brain.weapons（primary / secondary / melee）裡的抽象
    武器資料，跟 NPC 揹包裡的實物沒有關係。所以給槍時必須：
      1. 把槍（和彈匣/彈藥）真的轉進 NPC 揹包；
      2. 用 BanditWeapons.Make 生成對應的 brain.weapons 資料；
      3. Bandit.SetHands 換到手上。
    這樣它在 ManageCombat 裡就會像原版持槍 NPC 一樣射擊，而不是隻會近戰。
--------------------------------------------------------------------------]]

FJ = FJ or {}

function FJ.ItemName(item)
    local name
    pcall(function() name = item:getName() end)
    if not name or name == "" then
        pcall(function() name = item:getFullType():match("[^%.]+$") end)
    end
    return name or "?"
end

function FJ.EnsureWeapons(brain)
    brain.weapons = brain.weapons or {}
    brain.weapons.melee = brain.weapons.melee or "Base.BareHands"
    for _, slot in ipairs({ "primary", "secondary" }) do
        local w = brain.weapons[slot]
        if type(w) ~= "table" then w = {} end
        w.bulletsLeft = w.bulletsLeft or 0
        w.magCount = w.magCount or 0
        brain.weapons[slot] = w
    end
end

local function transfer(pinv, binv, item)
    pinv:Remove(item)
    binv:AddItem(item)
end

--- PZ 的 getItems() 是 Java ArrayList，只能按下標取
function FJ.SnapshotItems(inv)
    local out = {}
    if not inv then return out end
    local items = inv:getItems()
    if not items then return out end
    for i = 0, items:size() - 1 do
        out[i + 1] = items:get(i)
    end
    return out
end

local function findAmmo(pinv, magType, boxType)
    local mags, boxes = {}, {}
    for _, it in ipairs(FJ.SnapshotItems(pinv)) do
        local t = it:getFullType()
        if magType and t == magType then
            table.insert(mags, it)
        elseif boxType and t == boxType then
            table.insert(boxes, it)
        end
    end
    return mags, boxes
end

--- 給一件物品（非武器也走這裡）
function FJ.GiveItem(bandit, item)
    if not item then return end
    local player = getPlayer()
    if not player then return end
    FJ.Say(bandit, FJ.T("cq003") .. FJ.ItemName(item) .. ".", 0.7, 1, 0.8)
    transfer(player:getInventory(), bandit:getInventory(), item)
end

--- 給一件武器：登記進 brain.weapons，並把彈藥/彈匣一起給過去
function FJ.GiveWeapon(bandit, item)
    if not item then return end
    local brain = BanditBrain.Get(bandit)
    local player = getPlayer()
    if not brain or not player then return end

    FJ.EnsureWeapons(brain)

    local pinv = player:getInventory()
    local binv = bandit:getInventory()
    local ft = item:getFullType()

    local wt = WeaponType.UNARMED
    pcall(function() wt = WeaponType.getWeaponType(item) end)
    local isFirearm = (wt == WeaponType.FIREARM or wt == WeaponType.HANDGUN)

    if isFirearm then
        local gunItem
        pcall(function() gunItem = BanditCompatibility.InstanceItem(ft) end)

        local magType, boxType
        if gunItem then
            pcall(function() magType = gunItem:getMagazineType() end)
            pcall(function() boxType = gunItem:getAmmoBox() end)
        end

        local mags, boxes = findAmmo(pinv, magType, boxType)
        local boxCount = math.min(#boxes, 3)

        local data
        pcall(function() data = BanditWeapons.Make(ft, math.max(1, boxCount)) end)
        if not data then
            local magSize = 10
            if gunItem then
                local m = 0
                pcall(function() m = gunItem:getMaxAmmo() end)
                if m and m > 0 then magSize = m end
            end
            data = {
                name = ft, type = "mag", bulletsLeft = magSize, magSize = magSize,
                magCount = 0, clipIn = true, racked = false,
            }
        end
        data.magCount = (data.magCount or 0) + math.min(#mags, 5)

        local slot = (wt == WeaponType.HANDGUN) and "secondary" or "primary"
        brain.weapons[slot] = data

        for i = 1, math.min(#mags, 5) do transfer(pinv, binv, mags[i]) end
        for i = 1, boxCount do transfer(pinv, binv, boxes[i]) end

        FJ.Say(bandit, string.format(FJ.T("cq004"), FJ.ItemName(item),
            slot == "secondary" and FJ.T("cq005") or FJ.T("cq006")), 0.7, 1, 0.8)
    else
        brain.weapons.melee = ft
        FJ.Say(bandit, FJ.T("cq003") .. FJ.ItemName(item) .. FJ.T("cq007"), 0.7, 1, 0.8)
    end

    transfer(pinv, binv, item)
    BanditBrain.Update(bandit, brain)

    local best = "Base.BareHands"
    pcall(function() best = Bandit.GetBestWeapon(bandit) or "Base.BareHands" end)
    pcall(function() Bandit.SetHands(bandit, best) end)
end

--- 自動把揹包裡匹配的彈匣/彈藥補給到 NPC 現有的槍上
function FJ.GiveAmmo(bandit)
    local brain = BanditBrain.Get(bandit)
    local player = getPlayer()
    if not brain or not player then return end
    FJ.EnsureWeapons(brain)

    local pinv = player:getInventory()
    local binv = bandit:getInventory()
    local given = 0

    for _, slot in ipairs({ "primary", "secondary" }) do
        local w = brain.weapons[slot]
        if w and w.name then
            local gunItem
            pcall(function() gunItem = BanditCompatibility.InstanceItem(w.name) end)
            if gunItem then
                local magType, boxType
                pcall(function() magType = gunItem:getMagazineType() end)
                pcall(function() boxType = gunItem:getAmmoBox() end)
                local mags, boxes = findAmmo(pinv, magType, boxType)

                local take = math.min(#mags, 5)
                for i = 1, take do
                    transfer(pinv, binv, mags[i])
                    w.magCount = (w.magCount or 0) + 1
                    given = given + 1
                end

                if #boxes > 0 then
                    local n = math.min(#boxes, 3)
                    local data
                    pcall(function() data = BanditWeapons.Make(w.name, n) end)
                    if data then
                        if data.type == "nomag" then
                            w.ammoCount = (w.ammoCount or 0) + (data.ammoCount or 0)
                        else
                            w.magCount = (w.magCount or 0) + (data.magCount or 0)
                        end
                    end
                    for i = 1, n do
                        transfer(pinv, binv, boxes[i])
                        given = given + 1
                    end
                end
            end
        end
    end

    BanditBrain.Update(bandit, brain)
    if given > 0 then
        FJ.Say(bandit, FJ.T("cq008"), 0.7, 1, 0.8)
    else
        FJ.Say(bandit, FJ.T("cq009"), 0.9, 0.6, 0.4)
    end
end
