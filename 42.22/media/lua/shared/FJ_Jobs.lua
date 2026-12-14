--[[--------------------------------------------------------------------------
    Companion Jobs - 工作計劃器（每次任務佇列排空時被呼叫一次）
    每個 Job 負責把“接下來要做的事”寫進 tasks 陣列（Bandits 的 task 表格式）。
--------------------------------------------------------------------------]]

FJ = FJ or {}
FJ.Jobs = FJ.Jobs or {}
local J = FJ.Jobs

local FORAGE_LOOT = {
    Forest     = { "Base.Berries", "Base.MushroomGeneric1", "Base.MushroomGeneric2", "Base.Twigs", "Base.TreeBranch" },
    DeepForest = { "Base.Berries", "Base.MushroomGeneric1", "Base.MushroomGeneric2", "Base.Twigs", "Base.TreeBranch" },
    Vegitation = { "Base.WildGarlic", "Base.Berries", "Base.Twigs" },
    FarmLand   = { "Base.Berries", "Base.WildGarlic", "Base.Twigs" },
}

-- 工具/裝備，不清算進儲物箱
local KEEP_TYPES = {
    ["Base.WateredCan"] = true,
    ["Base.Broom"] = true,
    ["Base.Bleach"] = true,
    ["Base.PetrolCan"] = true,
    ["Base.ElectronicsScrap"] = true,
}

local function homeOf(bandit, fj)
    if fj and fj.home then return fj.home.x, fj.home.y, fj.home.z end
    local master = BanditPlayer.GetMasterPlayer(bandit)
    if master then return math.floor(master:getX()), math.floor(master:getY()), master:getZ() end
    return math.floor(bandit:getX()), math.floor(bandit:getY()), bandit:getZ()
end

local function walk(bandit, tasks, x, y, z, d)
    local walkType = (d or 0) > 28 and "Run" or "Walk"
    tasks[#tasks + 1] = BanditUtils.GetMoveTask(0, x, y, z, walkType, d or 0, false)
end

--- 走到某個格子旁邊；已在範圍內返回 true（並把當前動作追加進 tasks）
local function approach(bandit, tasks, x, y, z, range)
    if not x or not y then return false end
    z = z or bandit:getZ()

    if math.abs(bandit:getZ() - z) >= 1 then
        walk(bandit, tasks, x + 0.5, y + 0.5, z, FJ.Dist(bandit:getX(), bandit:getY(), x, y))
        return false
    end

    local d = FJ.Dist(bandit:getX(), bandit:getY(), x + 0.5, y + 0.5)
    if d <= (range or 1.3) then return true end

    local sq = FJ.Square(x, y, z)
    local access = sq and AdjacentFreeTileFinder.Find(sq, bandit)
    if access then
        walk(bandit, tasks, access:getX() + 0.5, access:getY() + 0.5, access:getZ(), d)
    else
        walk(bandit, tasks, x + 0.5, y + 0.5, z, d)
    end
    return false
end

local function nearestWhere(bandit, list, fj, predicate)
    if not list or #list == 0 then return nil end
    local hx, hy = homeOf(bandit, fj)
    local bx, by = bandit:getX(), bandit:getY()
    local best, bestD = nil, 80
    for _, e in ipairs(list) do
        if (not predicate) or predicate(e) then
            local hd = FJ.Dist(e.x + 0.5, e.y + 0.5, hx + 0.5, hy + 0.5)
            if hd <= FJ.WORK_RADIUS then
                local d = FJ.Dist(bx, by, e.x + 0.5, e.y + 0.5)
                if d < bestD then best, bestD = e, d end
            end
        end
    end
    return best
end

local function nearest(bandit, list, fj)
    return nearestWhere(bandit, list, fj, nil)
end

local function key(x, y, z)
    return tostring(x) .. ":" .. tostring(y) .. ":" .. tostring(z)
end

-- ---------------------------------------------------------------------------
-- 伐木
-- ---------------------------------------------------------------------------
function J.Chop(bandit, fj, data, tasks, quiet)
    local axe = FJ.FindChopTool(bandit)
    if not axe then
        if not quiet then FJ.Need(bandit, FJ.T("cq126")) end
        return
    end

    local tree = nearestWhere(bandit, data.trees, fj, function(e)
        return not FJ.OnCooldown(fj, "tree", key(e.x, e.y, e.z))
    end)
    if not tree then
        if not quiet then FJ.Need(bandit, FJ.T("cq127")) end
        return
    end

    local sq = FJ.Square(tree.x, tree.y, tree.z)
    if not sq or not sq:HasTree() then
        FJ.SetCooldown(fj, "tree", key(tree.x, tree.y, tree.z), 300)
        return
    end

    if not approach(bandit, tasks, tree.x, tree.y, tree.z, 1.6) then return end
    tasks[#tasks + 1] = {
        action = "FJChopTree", anim = "ChopTree", time = 1500,
        x = tree.x, y = tree.y, z = tree.z,
    }
end

-- ---------------------------------------------------------------------------
-- 種田澆水
-- ---------------------------------------------------------------------------
function J.Farm(bandit, fj, data, tasks, quiet)
    local plant = nearestWhere(bandit, data.plants, fj, function(e)
        return e.plant and (e.plant.waterLvl or 0) < (e.plant.waterNeeded or 100)
    end)
    if not plant then
        if not quiet then FJ.Need(bandit, FJ.T("cq128")) end
        return
    end

    local can = FJ.FindInv(bandit, "Base.WateredCan")
    if not can then
        if not quiet then FJ.Need(bandit, FJ.T("cq129")) end
        return
    end

    if (can:getUsedDelta() or 0) <= 0 then
        local src = nearest(bandit, data.sources, fj)
        if not src then
            if not quiet then FJ.Need(bandit, FJ.T("cq130")) end
            return
        end
        if not approach(bandit, tasks, src.x, src.y, src.z, 1.6) then return end
        tasks[#tasks + 1] = {
            action = "FJFill", anim = "FillBucket", time = 300,
            itemType = "Base.WateredCan", x = src.x, y = src.y, z = src.z,
        }
        return
    end

    if not approach(bandit, tasks, plant.x, plant.y, plant.z, 1.6) then return end
    tasks[#tasks + 1] = {
        action = "FJFarmWater", anim = "PourWateringCan", time = 250,
        itemType = "Base.WateredCan", x = plant.x, y = plant.y, z = plant.z,
    }
end

-- ---------------------------------------------------------------------------
-- 釣魚
-- ---------------------------------------------------------------------------
function J.Fish(bandit, fj, data, tasks, quiet)
    local water = nearest(bandit, data.water, fj)
    if not water then
        if not quiet then FJ.Need(bandit, FJ.T("cq131")) end
        return
    end
    if not approach(bandit, tasks, water.x, water.y, water.z, 1.5) then return end
    tasks[#tasks + 1] = {
        action = "Fishing", anim = "FishingSpearIdle", time = 1000,
        x = water.x + 0.5, y = water.y + 0.5,
    }
end

-- ---------------------------------------------------------------------------
-- 覓食
-- ---------------------------------------------------------------------------
function J.Forage(bandit, fj, data, tasks, quiet)
    local spot = data.forage
    if not spot then
        if not quiet then FJ.Need(bandit, FJ.T("cq132")) end
        return
    end
    if not approach(bandit, tasks, spot.x, spot.y, spot.z, 1.4) then return end

    local list = FORAGE_LOOT[spot.name] or FORAGE_LOOT.Forest
    local itemType = list[ZombRand(#list) + 1]
    tasks[#tasks + 1] = { action = "Drop", anim = "Forage", time = 400, itemType = itemType }
end

-- ---------------------------------------------------------------------------
-- 打掃血跡
-- ---------------------------------------------------------------------------
-- 給地施肥：缺肥的作物優先，沒有肥料就去附近容器取
function J.Fertilize(bandit, fj, data, tasks, quiet)
    local plant = nearestWhere(bandit, data.plants, fj, function(e)
        return e.plant and (tonumber(e.plant.fertilizer) or 0) < 2
            and (not e.plant.isAlive or e.plant:isAlive())
    end)
    if not plant then
        if not quiet then FJ.Need(bandit, FJ.T("cq133")) end
        return
    end

    local fert = FJ.FindInv(bandit, "Base.Fertilizer")
    if not fert then
        local src = nearest(bandit, data.fertilizers, fj)
        if not src then
            if not quiet then FJ.Need(bandit, FJ.T("cq134")) end
            return
        end
        if not approach(bandit, tasks, src.x, src.y, src.z, 1.6) then return end
        tasks[#tasks + 1] = {
            action = "TakeFromContainer", anim = "Loot", time = 60, cnt = 1,
            itemType = "Base.Fertilizer", x = src.x, y = src.y, z = src.z,
        }
        return
    end

    if not approach(bandit, tasks, plant.x, plant.y, plant.z, 1.6) then return end
    tasks[#tasks + 1] = {
        action = "FJFertilize", anim = "Fertilize", time = 80,
        itemType = "Base.Fertilizer", x = plant.x, y = plant.y, z = plant.z,
    }
end

function J.Clean(bandit, fj, data, tasks, quiet)
    if not FJ.FindInv(bandit, "Base.Broom") or not FJ.FindInv(bandit, "Base.Bleach") then
        if not quiet then FJ.Need(bandit, FJ.T("cq135")) end
        return
    end

    local blood = nearestWhere(bandit, data.blood, fj, function(e)
        return not FJ.OnCooldown(fj, "blood", key(e.x, e.y, e.z))
    end)
    if not blood then
        if not quiet then FJ.Need(bandit, FJ.T("cq136")) end
        return
    end

    if not approach(bandit, tasks, blood.x, blood.y, blood.z, 1.5) then return end
    tasks[#tasks + 1] = {
        action = "FJClean", anim = "Rake", time = 250,
        itemType = "Base.Broom", x = blood.x, y = blood.y, z = blood.z,
    }
end

-- ---------------------------------------------------------------------------
-- 發電機
-- ---------------------------------------------------------------------------
local function generatorWork(gen)
    if not gen then return nil end
    if (gen:getFuel() or 0) < 40 then return "refuel" end
    if (gen:getCondition() or 100) < 60 then return "fix" end
    if not gen:isActivated() then return "start" end
    return nil
end

function J.Generator(bandit, fj, data, tasks, quiet)
    local entry = nearestWhere(bandit, data.generators, fj, function(e)
        return generatorWork(e.gen) ~= nil
    end)
    if not entry then
        if not quiet then FJ.Need(bandit, FJ.T("cq137")) end
        return
    end

    local work = generatorWork(entry.gen)

    if work == "refuel" then
        if not FJ.FindInv(bandit, "Base.PetrolCan") then
            if not quiet then FJ.Need(bandit, FJ.T("cq138")) end
            return
        end
        if not approach(bandit, tasks, entry.x, entry.y, entry.z, 1.6) then return end
        tasks[#tasks + 1] = { action = "GeneratorRefill", anim = "Refuel", time = 120, x = entry.x, y = entry.y, z = entry.z }
        return
    end

    if work == "fix" then
        if not FJ.FindInv(bandit, "Base.ElectronicsScrap") then
            if not quiet then FJ.Need(bandit, FJ.T("cq139")) end
            return
        end
        if not approach(bandit, tasks, entry.x, entry.y, entry.z, 1.6) then return end
        tasks[#tasks + 1] = { action = "GeneratorFix", anim = "LootLow", time = 150, x = entry.x, y = entry.y, z = entry.z }
        return
    end

    if not approach(bandit, tasks, entry.x, entry.y, entry.z, 1.6) then return end
    tasks[#tasks + 1] = { action = "GeneratorToggle", anim = "LootLow", time = 100, status = true, x = entry.x, y = entry.y, z = entry.z }
end

-- ---------------------------------------------------------------------------
-- 拾荒搬運：搜刮附近容器 → 把揹包裡的東西存進工作區容器
-- ---------------------------------------------------------------------------
function J.Haul(bandit, fj, data, tasks, quiet)
    local hx, hy, hz = homeOf(bandit, fj)
    local storage = FJ.Scan.Storage(data, { x = hx, y = hy, z = hz })
    if not storage then
        if not quiet then FJ.Need(bandit, FJ.T("cq140")) end
        return
    end

    local stash = {}
    local items = bandit:getInventory():getItems()
    for i = 0, items:size() - 1 do
        local item = items:get(i)
        local ft = item:getFullType()
        local isTool = KEEP_TYPES[ft] or (ItemTag and ItemTag.CHOP_TREE and item:hasTag(ItemTag.CHOP_TREE))
        if not item:isEquipped() and not isTool then
            stash[#stash + 1] = ft
            if #stash >= 6 then break end
        end
    end

    if #stash > 0 then
        if not approach(bandit, tasks, storage.x, storage.y, storage.z, 1.5) then return end
        for _, ft in ipairs(stash) do
            tasks[#tasks + 1] = {
                action = "FJStore", anim = "Loot", time = 40,
                itemType = ft, x = storage.x, y = storage.y, z = storage.z,
            }
        end
        return
    end

    local container = nearestWhere(bandit, data.containers, fj, function(e)
        if e.x == storage.x and e.y == storage.y and e.z == storage.z then return false end
        if (e.count or 0) == 0 then return false end
        -- 營地自己家 6 格內的容器不搜（避免把剛存進去的東西又搜出來）
        if FJ.Dist(e.x, e.y, hx, hy) <= 6 then return false end
        return not FJ.OnCooldown(fj, "loot", key(e.x, e.y, e.z))
    end)
    if not container then
        if not quiet then FJ.Need(bandit, FJ.T("cq141")) end
        return
    end

    if not approach(bandit, tasks, container.x, container.y, container.z, 1.5) then return end
    tasks[#tasks + 1] = { action = "LootItems", anim = "Loot", time = 200, x = container.x, y = container.y, z = container.z }
end

-- ---------------------------------------------------------------------------
-- 守衛
-- ---------------------------------------------------------------------------
function J.Guard(bandit, fj, data, tasks, quiet)
    local gx, gy, gz
    if BanditPost then
        local post = BanditPost.GetClosestFree(bandit, "guard", 25)
        if post then gx, gy, gz = post.x, post.y, post.z end
    end
    if not gx then gx, gy, gz = homeOf(bandit, fj) end

    Bandit.ForceStationary(bandit, false)
    if not approach(bandit, tasks, gx, gy, gz, 1.4) then return end
    Bandit.ForceStationary(bandit, true)
    tasks[#tasks + 1] = FJ.IdleTask(bandit)
end

-- ---------------------------------------------------------------------------
-- 自動找活（按優先順序輪轉，每項工作做 3 次後休息 90 秒，避免只砍樹）
-- ---------------------------------------------------------------------------
function J.Campfire(bandit, fj, data, tasks)
    local hour = getGameTime():getHour()
    if hour >= 4 and hour < 20 then return end
    local fire = nearestWhere(bandit, data.fires, fj, function(e)
        return e.fire and ((tonumber(e.fire.fuelAmt) or 0) < 240 or not e.fire.isLit)
            and not FJ.OnCooldown(fj, "fire", key(e.x, e.y, e.z))
    end)
    if not fire then return end
    local log = FJ.FindInv(bandit, "Base.Log")
    local fuel = tonumber(fire.fire.fuelAmt) or 0
    if not log and fuel < 240 and (fire.fire.isLit or fuel <= 0) then
        local source = nearestWhere(bandit, data.containers, fj, function(e)
            if not e.cont or not e.cont.getItemCountFromTypeRecurse then return false end
            local ok, count = pcall(function() return e.cont:getItemCountFromTypeRecurse("Base.Log") end)
            return ok and (tonumber(count) or 0) > 0
        end)
        if not source then return end
        if not approach(bandit, tasks, source.x, source.y, source.z, 1.6) then return end
        tasks[#tasks + 1] = { action = "FJFetchLog", anim = "Loot", time = 60, cnt = 1,
            itemType = "Base.Log", x = source.x, y = source.y, z = source.z }
        return
    end
    if not approach(bandit, tasks, fire.x, fire.y, fire.z, 1.6) then return end
    tasks[#tasks + 1] = { action = "FJCampfire", anim = "Loot", time = 100,
        x = fire.x, y = fire.y, z = fire.z }
end

local AUTO_ORDER = {
    { "Campfire", "campfire" },
    { "Generator", "generator" },
    { "Farm", "farm" },
    { "Fertilize", "fertilize" },
    { "Clean", "clean" },
    { "Chop", "chop" },
    { "Haul", "haul" },
    { "Fish", "fish" },
    { "Forage", "forage" },
}

function J.Auto(bandit, fj, data, tasks)
    for _, entry in ipairs(AUTO_ORDER) do
        local fnName, jobKey = entry[1], entry[2]
        if not FJ.OnCooldown(fj, "jobcd", jobKey) then
            local before = #tasks
            local ok, err = pcall(J[fnName], bandit, fj, data, tasks, true)
            if not ok then
                FJ.Log("auto job '" .. jobKey .. "' error: " .. tostring(err))
                for i = #tasks, before + 1, -1 do tasks[i] = nil end
                FJ.SetCooldown(fj, "jobcd", jobKey, 60)
            end
            if #tasks > before then
                fj.mem.autoJob = jobKey
                return
            end
        end
    end
    fj.mem.autoJob = nil
end

-- ---------------------------------------------------------------------------
function FJ.Jobs.Run(bandit, fj, data, tasks)
    local job = fj.job
    if not job or job == "follow" then return end

    if job == "auto" then
        J.Auto(bandit, fj, data, tasks)
        return
    end

    local map = {
        chop = J.Chop, farm = J.Farm, fertilize = J.Fertilize, fish = J.Fish, forage = J.Forage,
        clean = J.Clean, generator = J.Generator, haul = J.Haul, guard = J.Guard,
    }
    local fn = map[job]
    if fn then fn(bandit, fj, data, tasks, false) end
end
