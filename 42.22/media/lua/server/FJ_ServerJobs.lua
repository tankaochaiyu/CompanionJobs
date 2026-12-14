--[[--------------------------------------------------------------------------
    Companion Jobs - server side companion brain (Build 42 dedicated server)

    The Bandits framework keeps its AI in client Lua (BanditUpdate.lua), so on a
    dedicated server nobody "owns" a companion's decisions. This module takes
    that job over on the server: it scans the world around a work area, picks a
    chore for every recruited companion, and drives the NPC (pathfinding plus
    world actions) from the server, so every client sees the same behaviour.

    Single player is untouched: this file bails out unless we run on a
    dedicated server (isServer() and not isClient()).
--------------------------------------------------------------------------]]

if not isServer() then return end
if isClient() then return end

FJ = FJ or {}
FJ.Server = FJ.Server or {}
local S = FJ.Server

S.RADIUS = 20          -- squares scanned around the work area
S.TICK = 20            -- server ticks between two thinking passes
S.SCAN_TTL = 8000      -- ms a world scan stays valid
S.MAX_TASK_TICKS = 1200

S.state = {}           -- banditId -> current action
S.scan = {}            -- "x:y:z" -> { t = ms, d = data }

local function log(msg) print("[CompanionJobs][server] " .. tostring(msg)) end

local function nowMs()
    return FJ.Now()
end

local function brainOf(zombie)
    if not zombie or not BanditBrain then return nil end
    local brain = BanditBrain.Get(zombie)
    if brain then return brain end
    if GetBanditClusterData and BanditUtils and BanditUtils.GetZombieID then
        local id = BanditUtils.GetZombieID(zombie)
        local cluster = id and GetBanditClusterData(id)
        return cluster and cluster[id] or nil
    end
    return nil
end

local function idOf(zombie)
    local brain = brainOf(zombie)
    if brain and brain.id then return brain.id end
    if BanditUtils and BanditUtils.GetZombieID then return BanditUtils.GetZombieID(zombie) end
    return nil
end

local function squareAt(x, y, z)
    if not x or not y or not z then return nil end
    local cell = getCell()
    if not cell then return nil end
    return cell:getGridSquare(math.floor(x), math.floor(y), math.floor(z))
end

local function transmit(zombie)
    if zombie and zombie.transmitModData then
        pcall(function() zombie:transmitModData() end)
    end
end

--- friendly bandit with a brain, controlled by us
local function isFriendlyBandit(zombie)
    if not zombie or zombie:isDead() then return false end
    local brain = brainOf(zombie)
    if not brain then return false end
    if brain.hostile or brain.hostileP then return false end
    return zombie:getVariableBoolean("Bandit")
end

local function findBandit(id)
    if not id then return nil end
    local list = getCell():getZombieList()
    for i = 0, list:size() - 1 do
        local zombie = list:get(i)
        if idOf(zombie) == id and brainOf(zombie) then
            return zombie
        end
    end
    return nil
end

local function masterOf(zombie)
    local brain = brainOf(zombie)
    if not brain or not brain.master then return nil end
    local ok, player = pcall(getPlayerByOnlineID, brain.master)
    if ok and player and player:isAlive() then return player end
    return nil
end

----------------------------------------------------------------------
-- world scan
----------------------------------------------------------------------

local function plantAt(x, y, z)
    if not SFarmingSystem or not SFarmingSystem.instance then return nil end
    local system = SFarmingSystem.instance
    if not system.getLuaObjectAt then return nil end
    local ok, plant = pcall(function() return system:getLuaObjectAt(x, y, z) end)
    if ok then return plant end
    return nil
end

local function campfireSystem()
    if not SCampfireSystem or not SCampfireSystem.instance then return nil end
    return SCampfireSystem.instance
end

-- every campfire (any crafting variant) that the camping system knows about
local function scanCampfires(hx, hy, hz, r)
    local out = {}
    local system = campfireSystem()
    if not system or not system.getLuaObjectCount then return out end
    local ok, count = pcall(function() return system:getLuaObjectCount() end)
    if not ok or not count then return out end
    for i = 0, count - 1 do
        local ok2, obj = pcall(function() return system:getLuaObjectByIndex(i) end)
        if ok2 and obj and obj.x and obj.y then
            local dz = math.abs((obj.z or hz) - hz)
            if dz <= 1 and FJ.Dist(hx, hy, obj.x, obj.y) <= r then
                out[#out + 1] = { x = obj.x, y = obj.y, z = obj.z or hz, campfire = obj }
            end
        end
    end
    return out
end

local function isNight()
    local hour = getGameTime():getHour()
    return hour >= 20 or hour < 4
end

local function nightNumber()
    local ok, days = pcall(function() return getGameTime():getNightsSurvived() end)
    return ok and days or 0
end

local function fireNeedsWork(entry)
    local obj = entry.campfire
    if obj then
        local fuel = tonumber(obj.fuelAmt) or 0
        return fuel < 240 or not obj.isLit, fuel, obj.isLit and true or false
    end
    local iso = entry.obj
    if not iso then return false end
    local fuel, lit = 0, false
    pcall(function() fuel = tonumber(iso:getFuelAmount()) or 0 end)
    pcall(function() lit = iso:isLit() end)
    return fuel < 240 or not lit, fuel, lit
end

-- Refuel + light only. Never creates fire on a random square: the object must be a
-- camping campfire global object, an IsoFireplace or an IsoBarbecue.
local function serviceFire(entry)
    local obj = entry.campfire
    if obj then
        local fuel = tonumber(obj.fuelAmt) or 0
        if fuel < 240 then
            pcall(function() obj:addFuel(360 - fuel) end)
        end
        if not obj.isLit then
            pcall(function() obj:lightFire() end)
        end
        return true
    end
    local iso = entry.obj
    if not iso then return false end
    local fuel, lit = 0, false
    pcall(function() fuel = tonumber(iso:getFuelAmount()) or 0 end)
    pcall(function() lit = iso:isLit() end)
    if fuel < 240 then
        pcall(function() iso:addFuel(360 - fuel) end)
    end
    if not lit then
        pcall(function() iso:setLit(true) end)
    end
    return true
end

local function scanArea(hx, hy, hz)
    local data = { trees = {}, plants = {}, bloods = {}, containers = {}, gens = {}, fluids = {}, waters = {}, fires = {}, fertilizers = {} }
    local cell = getCell()
    if not cell then return data end
    local r = S.RADIUS
    local r2 = r * r

    for dx = -r, r do
        for dy = -r, r do
            if dx * dx + dy * dy <= r2 then
                local sx, sy = hx + dx, hy + dy
                local square = cell:getGridSquare(sx, sy, hz)
                if square then
                    if square:HasTree() and #data.trees < 60 then
                        data.trees[#data.trees + 1] = { x = sx, y = sy, z = hz }
                    end

                    if square:haveBlood() and #data.bloods < 30 then
                        data.bloods[#data.bloods + 1] = { x = sx, y = sy, z = hz }
                    end

                    local props = square:getProperties()
                    if props and props:has(IsoFlagType.water) and #data.waters < 30 then
                        data.waters[#data.waters + 1] = { x = sx, y = sy, z = hz }
                    end

                    local objects = square:getObjects()
                    if objects then
                        for i = 0, objects:size() - 1 do
                            local object = objects:get(i)
                            if object then
                                if instanceof(object, "IsoGenerator") and #data.gens < 12 then
                                    data.gens[#data.gens + 1] = { x = sx, y = sy, z = hz, obj = object }
                                end
                                -- fireplaces / barbecues / fire pits are all IsoFireplace or IsoBarbecue
                                if (instanceof(object, "IsoFireplace") or instanceof(object, "IsoBarbecue")) and #data.fires < 20 then
                                    data.fires[#data.fires + 1] = { x = sx, y = sy, z = hz, obj = object }
                                end
                                if object.getContainer then
                                    local container = object:getContainer()
                                    if container and container:getItems():size() > 0 and #data.containers < 40 then
                                        data.containers[#data.containers + 1] = {
                                            x = sx, y = sy, z = hz, obj = object,
                                            cont = container, cnt = container:getItems():size(),
                                        }
                                    end
                                    if container and #data.fertilizers < 10 then
                                        local okf, fert = pcall(function() return container:getItemCountFromTypeRecurse("Base.Fertilizer") end)
                                        if okf and (tonumber(fert) or 0) > 0 then
                                            data.fertilizers[#data.fertilizers + 1] = { x = sx, y = sy, z = hz, cont = container }
                                        end
                                    end
                                end
                                if object.getFluidAmount and #data.fluids < 30 then
                                    local amount = tonumber(object:getFluidAmount()) or 0
                                    if amount > 0 then
                                        data.fluids[#data.fluids + 1] = { x = sx, y = sy, z = hz, obj = object, amt = amount }
                                    end
                                end
                            end
                        end
                    end

                    local plant = plantAt(sx, sy, hz)
                    if plant and #data.plants < 40 then
                        data.plants[#data.plants + 1] = { x = sx, y = sy, z = hz, plant = plant }
                    end
                end
            end
        end
    end

    for _, entry in ipairs(scanCampfires(hx, hy, hz, r)) do
        data.fires[#data.fires + 1] = entry
    end

    return data
end

local function getScan(home)
    local key = tostring(home.x) .. ":" .. tostring(home.y) .. ":" .. tostring(home.z)
    local cached = S.scan[key]
    local t = nowMs()
    if cached and t - cached.t < S.SCAN_TTL then return cached.d end
    local data = scanArea(home.x, home.y, home.z)
    S.scan = { [key] = { t = t, d = data } }
    return data
end

----------------------------------------------------------------------
-- inventory helpers
----------------------------------------------------------------------

local function invOf(zombie)
    return zombie:getInventory()
end

local function findItem(zombie, fullType, tagName)
    local inv = invOf(zombie)
    if not inv then return nil end
    local items = inv:getItems()
    for i = 0, items:size() - 1 do
        local item = items:get(i)
        if fullType and item:getFullType() == fullType then return item end
        if tagName and ItemTag and ItemTag[tagName] and item:hasTag(ItemTag[tagName]) then return item end
    end
    return nil
end

local function ensureItem(zombie, fullType)
    local item = findItem(zombie, fullType)
    if item then return item end
    local ok, made = pcall(function() return InventoryItemFactory.CreateItem(fullType) end)
    if ok and made then
        invOf(zombie):AddItem(made)
        return made
    end
    return nil
end

local function ensureChopTool(zombie)
    return findItem(zombie, nil, "CHOP_TREE") or ensureItem(zombie, "Base.Axe")
end

----------------------------------------------------------------------
-- movement
----------------------------------------------------------------------

local function stopMoving(zombie)
    local finder = zombie:getPathFindBehavior2()
    if finder then
        pcall(function() finder:cancel() end)
        pcall(function() finder:reset() end)
    end
end

local function travel(zombie, st)
    st.moveTicks = (st.moveTicks or 0) + 1
    local dist = FJ.Dist(zombie:getX(), zombie:getY(), st.x, st.y)
    zombie:setVariable("BanditWalkType", dist > 22 and "Run" or "Walk")

    if st.moveTicks % 40 == 1 then
        local finder = zombie:getPathFindBehavior2()
        if finder and finder.pathToLocationF then
            pcall(function() finder:pathToLocationF(st.x, st.y, st.z or zombie:getZ()) end)
        end
    end

    return dist
end

----------------------------------------------------------------------
-- simple actions
----------------------------------------------------------------------

local function cooldown(fj, key, seconds)
    fj.mem.cooldowns = fj.mem.cooldowns or {}
    fj.mem.cooldowns[key] = nowMs() + (seconds or 60) * 1000
end

local function cooling(fj, key)
    if not fj.mem.cooldowns then return false end
    local t = fj.mem.cooldowns[key]
    return t ~= nil and t > nowMs()
end

local function runAction(zombie, st, fj, id)
    st.work = (st.work or 0) + 1

    if st.kind == "follow" then
        local master = masterOf(zombie)
        if not master then
            -- the master is offline: guard/patrol the home area instead of idling
            st.kind = "patrol"
            st.rest = 0
            return false
        end
        local dist = FJ.Dist(zombie:getX(), zombie:getY(), master:getX(), master:getY())
        if dist > 3.0 then
            st.x, st.y, st.z = master:getX(), master:getY(), master:getZ()
            zombie:setVariable("BanditWalkType", dist > 15 and "Run" or "Walk")
            if st.work % 30 == 1 then
                local finder = zombie:getPathFindBehavior2()
                if finder and finder.pathToLocationF then
                    pcall(function() finder:pathToLocationF(st.x, st.y, st.z) end)
                end
            end
            return false
        end
        return false
    end

    if st.kind == "guard" then
        return false
    end

    if st.x and not st.arrived then
        local dist = travel(zombie, st)
        if dist <= (st.range or 1.8) then
            st.arrived = true
            st.work = 0
            stopMoving(zombie)
            if st.kind == "water" then
                local plant = plantAt(st.x, st.y, st.z)
                if plant then
                    local need = (plant.waterNeeded or 0) - (plant.waterLvl or 0)
                    if need > 0 then
                        local uses = math.min(math.ceil(need / 10), 10)
                        pcall(function()
                            if SFarmingSystemCommands and SFarmingSystemCommands.water then
                                SFarmingSystemCommands.water(nil, { x = st.x, y = st.y, z = st.z, uses = uses })
                            elseif plant.water then
                                plant:water(nil, uses)
                            end
                        end)
                    end
                end
                cooldown(fj, "water:" .. st.x .. ":" .. st.y, 120)
                return true
            end
            if st.kind == "fertilize" then
                local fert = findItem(zombie, "Base.Fertilizer")
                if fert then
                    local plant = plantAt(st.x, st.y, st.z)
                    if plant and (tonumber(plant.fertilizer) or 0) < 2 and plant.isAlive and plant:isAlive() then
                        pcall(function()
                            if SFarmingSystemCommands and SFarmingSystemCommands.fertilize then
                                SFarmingSystemCommands.fertilize(nil, { x = st.x, y = st.y, z = st.z, skill = 5, compost = false })
                            elseif plant.fertilize then
                                plant:fertilize({ skill = 5, compost = false })
                            end
                        end)
                        pcall(function() zombie:getInventory():Remove(fert) end)
                    end
                end
                cooldown(fj, "fert:" .. st.x .. ":" .. st.y, 300)
                return true
            end
            if st.kind == "chop" then
                local axe = ensureChopTool(zombie)
                if axe then zombie:setPrimaryHandItem(axe) end
            end
        else
            return false
        end
    end

    if st.kind == "chop" then
        local square = squareAt(st.x, st.y, st.z)
        local tree = square and square:getTree()
        if not tree or tree:getObjectIndex() == -1 then
            cooldown(fj, "tree:" .. st.x .. ":" .. st.y, 300)
            return true
        end
        local axe = findItem(zombie, nil, "CHOP_TREE")
        if not axe then return true end
        pcall(function() zombie:faceLocationF(st.x + 0.5, st.y + 0.5) end)
        if st.work % 20 == 0 then
            pcall(function() tree:WeaponHit(zombie, axe) end)
            st.hits = (st.hits or 0) + 1
            if st.hits >= 40 then
                cooldown(fj, "tree:" .. st.x .. ":" .. st.y, 300)
                return true
            end
        end
        return false
    end

    if st.kind == "clean" then
        if st.work >= 100 then
            local square = squareAt(st.x, st.y, st.z)
            if square then
                pcall(function() square:removeBlood(false, false) end)
                pcall(function() square:RecalcProperties() end)
            end
            cooldown(fj, "blood:" .. st.x .. ":" .. st.y, 180)
            return true
        end
        return false
    end

    if st.kind == "fill" then
        if st.work >= 60 then
            local can = ensureItem(zombie, "Base.WateredCan")
            if can and can.setUsedDelta then pcall(function() can:setUsedDelta(1) end) end
            cooldown(fj, "fill:" .. st.x .. ":" .. st.y, 300)
            return true
        end
        return false
    end

    if st.kind == "gen" then
        local square = squareAt(st.x, st.y, st.z)
        local gens = square and square:getObjects()
        if gens then
            for i = 0, gens:size() - 1 do
                local object = gens:get(i)
                if object and instanceof(object, "IsoGenerator") then
                    local fuel = object:getFuel()
                    if fuel < 40 then
                        pcall(function() object:setFuel(math.min(100, fuel + 40)) end)
                    end
                    if object:getCondition() < 60 then
                        pcall(function() object:setCondition(math.min(100, object:getCondition() + 10)) end)
                    end
                    if not object:isActivated() then
                        pcall(function() object:setActivated(true) end)
                    end
                    break
                end
            end
        end
        cooldown(fj, "gen:" .. st.x .. ":" .. st.y, 300)
        return true
    end

    if st.kind == "loot" then
        local square = squareAt(st.x, st.y, st.z)
        local objects = square and square:getObjects()
        local inv = invOf(zombie)
        local moved = 0
        if objects and inv then
            for i = 0, objects:size() - 1 do
                local object = objects:get(i)
                local container = object and object.getContainer and object:getContainer()
                if container and moved < 8 then
                    local items = container:getItems()
                    for j = items:size() - 1, 0, -1 do
                        if moved >= 8 then break end
                        local item = items:get(j)
                        container:Remove(item)
                        inv:AddItem(item)
                        moved = moved + 1
                    end
                end
            end
        end
        cooldown(fj, "loot:" .. st.x .. ":" .. st.y, 240)
        return true
    end

    if st.kind == "store" then
        local square = squareAt(st.x, st.y, st.z)
        local objects = square and square:getObjects()
        local inv = invOf(zombie)
        local moved = 0
        if objects and inv then
            for i = 0, objects:size() - 1 do
                local object = objects:get(i)
                local container = object and object.getContainer and object:getContainer()
                if container then
                    local items = inv:getItems()
                    for j = items:size() - 1, 0, -1 do
                        if moved >= 10 then break end
                        local item = items:get(j)
                        local keep = false
                        if ItemTag and ItemTag.CHOP_TREE and item:hasTag(ItemTag.CHOP_TREE) then keep = true end
                        local ft = item:getFullType()
                        if ft == "Base.WateredCan" or ft == "Base.Broom" or ft == "Base.Bleach" or
                           ft == "Base.PetrolCan" or ft == "Base.ElectronicsScrap" then
                            keep = true
                        end
                        if item == zombie:getPrimaryHandItem() then keep = true end
                        if not keep then
                            inv:Remove(item)
                            container:AddItem(item)
                            moved = moved + 1
                        end
                    end
                    break
                end
            end
        end
        cooldown(fj, "store:" .. st.x .. ":" .. st.y, 120)
        return true
    end

    if st.kind == "fish" then
        if st.work >= 300 then
            if ZombRand(2) == 0 then
                local fish = {
                    "Base.LargemouthBass", "Base.SmallmouthBass", "Base.Bluegill",
                    "Base.Catfish", "Base.Walleye", "Base.Panfish",
                }
                local item = ensureItem(zombie, fish[ZombRand(#fish) + 1])
                if item then log("caught " .. item:getFullType()) end
            end
            cooldown(fj, "fish:" .. st.x .. ":" .. st.y, 300)
            return true
        end
        return false
    end

    if st.kind == "forage" then
        if st.work >= 120 then
            local loot = { "Base.Berries", "Base.MushroomGeneric1", "Base.MushroomGeneric2", "Base.Twigs" }
            ensureItem(zombie, loot[ZombRand(#loot) + 1])
            cooldown(fj, "forage", 180)
            return true
        end
        return false
    end

    if st.kind == "getfert" then
        if st.work >= 20 then
            local cont = st.entry and st.entry.cont
            if cont then
                for _ = 1, 3 do
                    local item
                    pcall(function() item = cont:getFirstTypeRecurse("Base.Fertilizer") end)
                    if not item then break end
                    pcall(function() cont:Remove(item) end)
                    pcall(function() zombie:getInventory():AddItem(item) end)
                end
            end
            cooldown(fj, "getfert:" .. st.x .. ":" .. st.y, 600)
            return true
        end
        return false
    end

    if st.kind == "fire" then
        if st.work >= 30 then
            local ok = serviceFire(st.entry or {})
            if ok then
                local key = "fire:" .. st.x .. ":" .. st.y .. ":" .. st.z
                fj.mem = fj.mem or {}
                fj.mem.fireNight = fj.mem.fireNight or {}
                fj.mem.fireNight[key] = nightNumber()
                log("tended fire @ " .. st.x .. "," .. st.y)
            end
            return true
        end
        return false
    end

    if st.kind == "patrol" then
        if st.ticks < (st.rest or 0) then return false end
        if not st.wx then
            local ang = ZombRand(360) * math.pi / 180
            local d = 4 + ZombRand(7)
            local home = fj.home or { x = zombie:getX(), y = zombie:getY(), z = zombie:getZ() }
            st.wx = math.floor(home.x + math.cos(ang) * d)
            st.wy = math.floor(home.y + math.sin(ang) * d)
            st.wz = home.z
            st.moveTicks = 0
        end
        local dx, dy = st.wx - zombie:getX(), st.wy - zombie:getY()
        if dx * dx + dy * dy <= 1.2 then
            st.wx, st.wy, st.wz = nil, nil, nil
            st.rest = st.ticks + 300 + ZombRand(600)
            stopMoving(zombie)
            return false
        end
        st.moveTicks = (st.moveTicks or 0) + 1
        zombie:setVariable("BanditWalkType", "Walk")
        if st.moveTicks % 25 == 1 then
            local finder = zombie:getPathFindBehavior2()
            if finder and finder.pathToLocationF then
                pcall(function() finder:pathToLocationF(st.wx, st.wy, st.wz) end)
            end
        end
        return false
    end

    return true
end

----------------------------------------------------------------------
-- planner
----------------------------------------------------------------------

local function nearest(list, x, y, maxDist)
    local best, bestD
    for _, entry in ipairs(list) do
        local d = FJ.Dist(x, y, entry.x, entry.y)
        if d <= maxDist and (not bestD or d < bestD) then
            best, bestD = entry, d
        end
    end
    return best
end

local function pickAction(zombie, fj)
    local job = fj.job or "auto"
    if job == "follow" then return { kind = "follow" } end

    local home = fj.home
    if not home then
        home = { x = math.floor(zombie:getX()), y = math.floor(zombie:getY()), z = math.floor(zombie:getZ()) }
        fj.home = home
    end

    local data = getScan(home)
    local bx, by = zombie:getX(), zombie:getY()
    local reach = 60

    -- night fire watch: from 20:00 every campfire / fireplace / barbecue near home
    -- gets fuel and is lit once per night
    if isNight() then
        local key = "firewatch"
        if not cooling(fj, key) then
            fj.mem = fj.mem or {}
            fj.mem.fireNight = fj.mem.fireNight or {}
            local night = nightNumber()
            local best
            for _, entry in ipairs(data.fires) do
                local k = "fire:" .. entry.x .. ":" .. entry.y .. ":" .. entry.z
                if fj.mem.fireNight[k] ~= night then
                    local needs = fireNeedsWork(entry)
                    if needs then
                        local d = FJ.Dist(bx, by, entry.x, entry.y)
                        if d <= 30 and (not best or d < best.d) then
                            best = { entry = entry, d = d }
                        end
                    end
                end
            end
            if best then
                return { kind = "fire", x = best.entry.x, y = best.entry.y, z = best.entry.z, range = 2.0, entry = best.entry }
            end
            cooldown(fj, key, 300)
        end
    end

    if job == "guard" then
        return { kind = "patrol", x = home.x, y = home.y, z = home.z }
    end

    if job == "chop" or job == "auto" then
        local tree = nearest(data.trees, bx, by, reach)
        if tree and not cooling(fj, "tree:" .. tree.x .. ":" .. tree.y) then
            return { kind = "chop", x = tree.x, y = tree.y, z = tree.z, range = 1.8 }
        end
        if job == "chop" then return { kind = "patrol", x = home.x, y = home.y, z = home.z } end
    end

    if job == "farm" or job == "fertilize" or job == "auto" then
        local best
        for _, entry in ipairs(data.plants) do
            local plant = entry.plant
            if plant and (plant.waterNeeded or 0) > (plant.waterLvl or 0) and not cooling(fj, "water:" .. entry.x .. ":" .. entry.y) then
                local d = FJ.Dist(bx, by, entry.x, entry.y)
                if d <= reach and (not best or d < best.d) then
                    best = { entry = entry, d = d }
                end
            end
        end
        if best then
            return { kind = "water", x = best.entry.x, y = best.entry.y, z = best.entry.z, range = 2.6 }
        end

        local hungryPlant
        for _, entry in ipairs(data.plants) do
            local plant = entry.plant
            local alive = plant and plant.isAlive and plant:isAlive()
            if alive and (tonumber(plant.fertilizer) or 0) < 2 and not cooling(fj, "fert:" .. entry.x .. ":" .. entry.y) then
                local d = FJ.Dist(bx, by, entry.x, entry.y)
                if d <= reach and (not hungryPlant or d < hungryPlant.d) then
                    hungryPlant = { entry = entry, d = d }
                end
            end
        end
        if hungryPlant then
            if findItem(zombie, "Base.Fertilizer") then
                return { kind = "fertilize", x = hungryPlant.entry.x, y = hungryPlant.entry.y, z = hungryPlant.entry.z, range = 2.4 }
            end
            local supply = nearest(data.fertilizers, bx, by, reach)
            if supply then
                return { kind = "getfert", x = supply.x, y = supply.y, z = supply.z, range = 2.0, entry = supply }
            end
        end

        if job == "farm" then
            local source = nearest(data.fluids, bx, by, reach)
            if source then
                return { kind = "fill", x = source.x, y = source.y, z = source.z, range = 2.0 }
            end
            return { kind = "patrol", x = home.x, y = home.y, z = home.z }
        end
        if job == "fertilize" then
            return { kind = "patrol", x = home.x, y = home.y, z = home.z }
        end
    end

    if job == "clean" or job == "auto" then
        local blood = nearest(data.bloods, bx, by, reach)
        if blood and not cooling(fj, "blood:" .. blood.x .. ":" .. blood.y) then
            return { kind = "clean", x = blood.x, y = blood.y, z = blood.z, range = 2.0 }
        end
        if job == "clean" then return { kind = "patrol", x = home.x, y = home.y, z = home.z } end
    end

    if job == "generator" or job == "auto" then
        local gen
        for _, entry in ipairs(data.gens) do
            local object = entry.obj
            local fuel = object:getFuel()
            local condition = object:getCondition()
            if (fuel < 40 or condition < 60 or not object:isActivated()) and not cooling(fj, "gen:" .. entry.x .. ":" .. entry.y) then
                local d = FJ.Dist(bx, by, entry.x, entry.y)
                if d <= reach and (not gen or d < gen.d) then gen = { entry = entry, d = d } end
            end
        end
        if gen then
            return { kind = "gen", x = gen.entry.x, y = gen.entry.y, z = gen.entry.z, range = 2.0 }
        end
        if job == "generator" then return { kind = "patrol", x = home.x, y = home.y, z = home.z } end
    end

    if job == "haul" or job == "auto" then
        local storage = nearest(data.containers, home.x, home.y, 12)
        if storage then
            local inv = invOf(zombie)
            local storable = 0
            if inv then
                local items = inv:getItems()
                for i = 0, items:size() - 1 do
                    local item = items:get(i)
                    local ft = item:getFullType()
                    local keep = ft == "Base.WateredCan" or ft == "Base.Broom" or ft == "Base.Bleach" or
                                 ft == "Base.PetrolCan" or ft == "Base.ElectronicsScrap" or
                                 (ItemTag and ItemTag.CHOP_TREE and item:hasTag(ItemTag.CHOP_TREE))
                    if not keep then storable = storable + 1 end
                end
            end
            if storable >= 1 and not cooling(fj, "store:" .. storage.x .. ":" .. storage.y) then
                return { kind = "store", x = storage.x, y = storage.y, z = storage.z, range = 2.0 }
            end
        end
        local loot = nearest(data.containers, bx, by, reach)
        if loot and not cooling(fj, "loot:" .. loot.x .. ":" .. loot.y) then
            return { kind = "loot", x = loot.x, y = loot.y, z = loot.z, range = 2.0 }
        end
        if job == "haul" then return { kind = "patrol", x = home.x, y = home.y, z = home.z } end
    end

    if job == "fish" or job == "auto" then
        local water = nearest(data.waters, bx, by, reach)
        if water and not cooling(fj, "fish:" .. water.x .. ":" .. water.y) then
            return { kind = "fish", x = water.x, y = water.y, z = water.z, range = 1.6 }
        end
        if job == "fish" then return { kind = "patrol", x = home.x, y = home.y, z = home.z } end
    end

    if job == "forage" then
        if not cooling(fj, "forage") then
            return { kind = "forage", x = home.x, y = home.y, z = home.z, range = 1.0 }
        end
        return { kind = "patrol", x = home.x, y = home.y, z = home.z }
    end

    return { kind = "patrol", x = home.x, y = home.y, z = home.z }
end

----------------------------------------------------------------------
-- thinking
----------------------------------------------------------------------

local function step(zombie, fj, id)
    local st = S.state[id]
    if st then
        st.ticks = (st.ticks or 0) + 1
        local ok, done = pcall(runAction, zombie, st, fj, id)
        if not ok then
            log("action error: " .. tostring(done))
            S.state[id] = nil
            return
        end
        if done or st.ticks > (st.limit or S.MAX_TASK_TICKS) then
            S.state[id] = nil
            stopMoving(zombie)
        end
        return
    end

    local action = pickAction(zombie, fj)
    if action then
        action.ticks = 0
        S.state[id] = action
        if action.kind ~= "guard" and action.kind ~= "follow" then
            log("(" .. tostring(fj.job) .. ") " .. action.kind .. " @ " .. tostring(action.x) .. "," .. tostring(action.y))
        end
    end
end

local ticks = 0

local function onTick()
    ticks = ticks + 1
    if ticks % S.TICK ~= 0 then return end

    local list = getCell():getZombieList()
    if not list then return end

    -- companions keep working even with nobody online: a server that does not pause
    -- when empty keeps its world running, so the chores and the patrol must too
    local players = getOnlinePlayers()
    if players and players:size() > 0 and ticks % 600 == 0 then
        for i = 0, players:size() - 1 do
            sendServerCommand(players:get(i), "CompanionJobs", "Hello", {})
        end
    end

    for i = 0, list:size() - 1 do
        local zombie = list:get(i)
        if isFriendlyBandit(zombie) then
            local brain = brainOf(zombie)
            local id = idOf(zombie)
            if id and brain.fj and brain.fj.job and brain.fj.job ~= "follow" then
                step(zombie, brain.fj, id)
            elseif id and brain.fj and brain.fj.job == "follow" then
                if brain.program and brain.program.name == "Companion" then
                    step(zombie, brain.fj, id)
                end
            end
        end
    end
end

----------------------------------------------------------------------
-- giving items / weapons (server side)
----------------------------------------------------------------------

local function snapshot(inv)
    local out = {}
    if not inv then return out end
    local items = inv:getItems()
    if not items then return out end
    for i = 0, items:size() - 1 do out[i + 1] = items:get(i) end
    return out
end

local function ensureWeapons(brain)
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

local function weaponMeta(fullType)
    local magType, boxType, maxAmmo
    local ok, item = pcall(function() return InventoryItemFactory.CreateItem(fullType) end)
    if ok and item then
        pcall(function() magType = item:getMagazineType() end)
        pcall(function() boxType = item:getAmmoBox() end)
        pcall(function() maxAmmo = item:getMaxAmmo() end)
    end
    return magType, boxType, maxAmmo
end

local function tell(player, text)
    if player then sendServerCommand(player, "CompanionJobs", "Notify", { text = text }) end
end

local function transferPlayerItem(pinv, binv, item)
    pinv:Remove(item)
    sendRemoveItemFromContainer(pinv, item)
    binv:AddItem(item)
end

local function syncWeapons(id, brain)
    local cluster = GetBanditClusterData(id)
    if cluster and cluster[id] then cluster[id].weapons = brain.weapons end
    sendServerCommand("Commands", "UpdateBanditPart", { id = id, weapons = brain.weapons })
end

local function commandGive(player, args)
    local zombie = findBandit(args.id)
    if not zombie then return tell(player, FJ.T("cq080")) end
    local brain = brainOf(zombie)
    if not brain or not args.itemType then return end

    local pinv, binv = player:getInventory(), zombie:getInventory()
    local item
    for _, it in ipairs(snapshot(pinv)) do
        if it:getFullType() == args.itemType then item = it break end
    end
    if not item then return tell(player, FJ.T("cq081")) end

    local wt
    pcall(function() wt = WeaponType.getWeaponType(item) end)
    local isFirearm = wt == WeaponType.FIREARM or wt == WeaponType.HANDGUN
    local isWeapon = false
    pcall(function() isWeapon = item:IsWeapon() end)

    if isFirearm then
        ensureWeapons(brain)
        local magType, boxType, maxAmmo = weaponMeta(args.itemType)
        local mags, boxes = {}, {}
        for _, it in ipairs(snapshot(pinv)) do
            local t = it:getFullType()
            if magType and t == magType then mags[#mags + 1] = it
            elseif boxType and t == boxType then boxes[#boxes + 1] = it end
        end
        local boxCount = math.min(#boxes, 3)
        local data
        pcall(function() data = BanditWeapons.Make(args.itemType, math.max(1, boxCount)) end)
        if not data then
            local magSize = maxAmmo or 10
            data = { name = args.itemType, type = "mag", bulletsLeft = magSize, magSize = magSize, magCount = 0, clipIn = true, racked = false }
        end
        data.magCount = (data.magCount or 0) + math.min(#mags, 5)
        local slot = (wt == WeaponType.HANDGUN) and "secondary" or "primary"
        brain.weapons[slot] = data
        for i = 1, math.min(#mags, 5) do transferPlayerItem(pinv, binv, mags[i]) end
        for i = 1, boxCount do transferPlayerItem(pinv, binv, boxes[i]) end
    elseif isWeapon and wt ~= WeaponType.UNARMED then
        ensureWeapons(brain)
        brain.weapons.melee = args.itemType
    end

    transferPlayerItem(pinv, binv, item)
    BanditBrain.Update(zombie, brain)
    if isWeapon then syncWeapons(args.id, brain) end

    local best = "Base.BareHands"
    pcall(function() best = Bandit.GetBestWeapon(zombie) or "Base.BareHands" end)
    pcall(function() Bandit.SetHands(zombie, best) end)
    transmit(zombie)
    tell(player, FJ.T("cq082") .. tostring(item:getName()))
end

local function commandGiveAmmo(player, args)
    local zombie = findBandit(args.id)
    if not zombie then return end
    local brain = brainOf(zombie)
    if not brain then return end
    ensureWeapons(brain)

    local pinv, binv = player:getInventory(), zombie:getInventory()
    local given = 0

    for _, slot in ipairs({ "primary", "secondary" }) do
        local w = brain.weapons[slot]
        if w and w.name then
            local magType, boxType = weaponMeta(w.name)
            local mags, boxes = {}, {}
            for _, it in ipairs(snapshot(pinv)) do
                local t = it:getFullType()
                if magType and t == magType then mags[#mags + 1] = it
                elseif boxType and t == boxType then boxes[#boxes + 1] = it end
            end
            for i = 1, math.min(#mags, 5) do
                transferPlayerItem(pinv, binv, mags[i])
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
                    transferPlayerItem(pinv, binv, boxes[i])
                    given = given + 1
                end
            end
        end
    end

    BanditBrain.Update(zombie, brain)
    syncWeapons(args.id, brain)
    transmit(zombie)
    tell(player, given > 0 and (FJ.T("cq083") .. given .. FJ.T("cq084")) or FJ.T("cq085"))
end

----------------------------------------------------------------------
-- commands from the clients
----------------------------------------------------------------------

local function validCoordinates(args)
    return type(args.x) == "number" and type(args.y) == "number" and type(args.z) == "number"
        and args.x == args.x and args.y == args.y and args.z == args.z
        and math.abs(args.x) < 1000000 and math.abs(args.y) < 1000000 and math.abs(args.z) < 100
end

local function commandSetJob(player, args)
    local zombie = findBandit(args.id)
    if not zombie then return tell(player, FJ.T("cq080")) end
    local brain = brainOf(zombie)
    if not brain or brain.hostile or brain.hostileP or not FJ.jobNames[args.job] then return end
    if not brain.fj then brain.fj = {} end
    brain.fj.job = args.job
    brain.fj.mem = {}
    if validCoordinates(args) then
        brain.fj.home = { x = math.floor(args.x), y = math.floor(args.y), z = math.floor(args.z) }
    end
    S.state[args.id] = nil
    brain.program = { name = "Companion", stage = "Prepare" }
    BanditBrain.Update(zombie, brain)
    local cluster = GetBanditClusterData(args.id)
    if cluster and cluster[args.id] then cluster[args.id].fj = brain.fj; cluster[args.id].program = brain.program end
    sendServerCommand("Commands", "UpdateBanditPart", { id = args.id, fj = brain.fj, program = brain.program })
    sendServerCommand("CompanionJobs", "ResetTasks", { id = args.id })
    tell(player, FJ.T("cq086") .. tostring(args.job))
    log("player " .. tostring(player:getUsername()) .. " set job " .. tostring(args.job) .. " for " .. tostring(args.id))
end

local function commandSetHome(player, args)
    if not validCoordinates(args) then return end
    local zombie = findBandit(args.id)
    if not zombie then return end
    local brain = brainOf(zombie)
    if not brain then return end
    if not brain.fj then brain.fj = {} end
    brain.fj.home = { x = math.floor(args.x), y = math.floor(args.y), z = math.floor(args.z) }
    S.scan = {}
    BanditBrain.Update(zombie, brain)
    local cluster = GetBanditClusterData(args.id)
    if cluster and cluster[args.id] then cluster[args.id].fj = brain.fj end
    sendServerCommand("Commands", "UpdateBanditPart", { id = args.id, fj = brain.fj })
    sendServerCommand("CompanionJobs", "ResetTasks", { id = args.id })
    tell(player, FJ.T("cq087"))
end

local function commandRecruit(player, args)
    local zombie = findBandit(args.id)
    if not zombie then return tell(player, FJ.T("cq088")) end
    local brain = brainOf(zombie)
    if not brain or brain.hostile or brain.hostileP then return end
    brain.master = player:getOnlineID()
    if not brain.fj then brain.fj = {} end
    brain.fj.job = "follow"
    brain.fj.home = { x = math.floor(player:getX()), y = math.floor(player:getY()), z = math.floor(player:getZ()) }
    brain.program = { name = "Companion", stage = "Prepare" }
    BanditBrain.Update(zombie, brain)
    local cluster = GetBanditClusterData(args.id)
    if cluster and cluster[args.id] then cluster[args.id].fj = brain.fj; cluster[args.id].master = brain.master; cluster[args.id].program = brain.program end
    sendServerCommand("Commands", "UpdateBanditPart", { id = args.id, fj = brain.fj, master = brain.master, program = brain.program })
    sendServerCommand("CompanionJobs", "ResetTasks", { id = args.id })
    tell(player, FJ.T("cq089") .. tostring(brain.fullname or FJ.T("cq067")))
end

local function commandDismiss(player, args)
    local zombie = findBandit(args.id)
    if not zombie then return end
    local brain = brainOf(zombie)
    if not brain then return end
    if brain.fj then brain.fj.job = nil end
    brain.program = { name = "Looter", stage = "Prepare" }
    BanditBrain.Update(zombie, brain)
    local cluster = GetBanditClusterData(args.id)
    if cluster and cluster[args.id] then cluster[args.id].fj = brain.fj; cluster[args.id].program = brain.program end
    sendServerCommand("Commands", "UpdateBanditPart", { id = args.id, fj = brain.fj, program = brain.program })
    sendServerCommand("CompanionJobs", "ResetTasks", { id = args.id })
    tell(player, FJ.T("cq090"))
end

-- detailed status for the "view injuries and state" panel
local function commandStatus(player, args)
    local zombie = findBandit(args.id)
    if not zombie then return tell(player, FJ.T("cq080")) end
    local brain = brainOf(zombie)
    if not brain then return end
    local st = S.state[args.id]
    local fj = brain.fj or {}
    local out = {
        id = args.id,
        name = tostring(brain.fullname or FJ.T("cq067")),
        job = tostring(fj.job or "follow"),
        action = st and tostring(st.kind) or "idle",
        tx = st and st.x or nil,
        ty = st and st.y or nil,
        home = fj.home and (tostring(fj.home.x) .. "," .. tostring(fj.home.y)) or "?",
        health = 1.0,
        endurance = 1.0,
        fatigue = 0.0,
        parts = {},
        weapons = {},
    }
    pcall(function() out.health = tonumber(zombie:getHealth()) or 1.0 end)
    pcall(function() out.endurance = tonumber(zombie:getStats():get(CharacterStat.ENDURANCE)) or 1.0 end)
    pcall(function() out.fatigue = tonumber(zombie:getStats():get(CharacterStat.FATIGUE)) or 0.0 end)
    local okParts, parts = pcall(function() return zombie:getBodyDamage():getBodyParts() end)
    if okParts and parts then
        for i = 0, parts:size() - 1 do
            local part = parts:get(i)
            local entry = { type = "?", health = 100, bandage = false, bleed = false }
            pcall(function() entry.type = tostring(part:getType()) end)
            pcall(function() entry.health = tonumber(part:getHealth()) or 100 end)
            pcall(function() entry.bandage = part:isBandaged() and true or false end)
            pcall(function() entry.bleed = part:bleeding() and true or false end)
            out.parts[#out.parts + 1] = entry
        end
    end
    local w = brain.weapons or {}
    if w.primary and w.primary.name then
        out.weapons[#out.weapons + 1] = w.primary.name .. " (" .. tostring(w.primary.bulletsLeft or 0) .. ")"
    end
    if w.secondary and w.secondary.name then
        out.weapons[#out.weapons + 1] = w.secondary.name .. " (" .. tostring(w.secondary.bulletsLeft or 0) .. ")"
    end
    if w.melee then out.weapons[#out.weapons + 1] = tostring(w.melee) end
    sendServerCommand(player, "CompanionJobs", "StatusData", out)
end

Events.OnClientCommand.Add(function(module, command, player, args)
    if module ~= "CompanionJobs" then return end
    if not args then args = {} end
    if command == "SetJob" then commandSetJob(player, args)
    elseif command == "SetHome" then commandSetHome(player, args)
    elseif command == "Recruit" then commandRecruit(player, args)
    elseif command == "Dismiss" then commandDismiss(player, args)
    elseif command == "Give" then commandGive(player, args)
    elseif command == "GiveAmmo" then commandGiveAmmo(player, args)
    elseif command == "Status" then commandStatus(player, args)
    end
end)

log("server commands loaded")
