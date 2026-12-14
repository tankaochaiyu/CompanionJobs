--[[--------------------------------------------------------------------------
    Companion Jobs - 自定義 ZombieActions
    task 結構遵循 Bandits：{ action, anim, time, x, y, z, itemType, cnt }
    注意：引擎在 WORKING 狀態會自行 task.time = task.time - 1，
          所以這裡不要重複扣時間；onComplete 必須 return true 才會出隊。
--------------------------------------------------------------------------]]

FJ = FJ or {}
ZombieActions = ZombieActions or {}
local A = ZombieActions

A.FJFetchLog = {}
A.FJFetchLog.onStart = function() return true end
A.FJFetchLog.onWorking = function(zombie, task)
    zombie:faceLocationF(task.x + 0.5, task.y + 0.5)
    return false
end
A.FJFetchLog.onComplete = function(zombie, task)
    if BanditUtils.IsController(zombie) and A.TakeFromContainer and A.TakeFromContainer.onComplete then
        return A.TakeFromContainer.onComplete(zombie, task)
    end
    return true
end

A.FJCampfire = {}
A.FJCampfire.onStart = function() return true end
A.FJCampfire.onWorking = function(zombie, task)
    zombie:faceLocationF(task.x + 0.5, task.y + 0.5)
    return false
end
A.FJCampfire.onComplete = function(zombie, task)
    if not BanditUtils.IsController(zombie) then return true end
    local system = CCampfireSystem and CCampfireSystem.instance
    local player = getSpecificPlayer(0)
    local fire = system and system:getLuaObjectAt(task.x, task.y, task.z)
    if not fire or not player then return true end
    local fuel = tonumber(fire.fuelAmt) or 0
    if fuel < 240 then
        local log = FJ.FindInv(zombie, "Base.Log")
        if log then
            system:sendCommand(player, "addFuel", { x = task.x, y = task.y, z = task.z, fuelAmt = 360 })
            zombie:getInventory():Remove(log)
            fuel = fuel + 360
        elseif fuel <= 0 then
            return true
        end
    end
    if not fire.isLit and fuel > 0 then
        system:sendCommand(player, "lightFire", { x = task.x, y = task.y, z = task.z })
    end
    FJ.SetCooldown(FJ.Get(zombie), "fire", tostring(task.x) .. ":" .. tostring(task.y) .. ":" .. tostring(task.z), 120)
    return true
end

function FJ.CancelWorkTask(zombie)
    local brain = FJ.Brain(zombie)
    local task = brain and brain.tasks and brain.tasks[1]
    if not task then return end
    if task.action ~= "FJChopTree" and task.action ~= "FJFill"
        and task.action ~= "FJClean" and task.action ~= "FJFertilize" then return end
    local held = task.held
    task.held = nil
    if held then
        if zombie:getPrimaryHandItem() == held then zombie:setPrimaryHandItem(nil) end
        zombie:getInventory():AddItem(held)
    end
end

local function chopTag(item)
    return ItemTag and ItemTag.CHOP_TREE and item:hasTag(ItemTag.CHOP_TREE)
end

-- ===========================================================================
-- 砍樹
-- ===========================================================================
A.FJChopTree = {}

A.FJChopTree.onStart = function(zombie, task)
    local tool = zombie:getPrimaryHandItem()
    if not tool or not chopTag(tool) then
        tool = FJ.FindChopTool(zombie)
        if tool then
            zombie:getInventory():Remove(tool)
            zombie:setPrimaryHandItem(tool)
            task.held = tool
        end
    end
    return true
end

A.FJChopTree.onWorking = function(zombie, task)
    if (task.time or 0) <= 0 then
        A.FJChopTree.Release(zombie, task)
        FJ.SetCooldown(FJ.Get(zombie), "tree", tostring(task.x) .. ":" .. tostring(task.y) .. ":" .. tostring(task.z), 300)
        return true
    end

    local sq = FJ.Square(task.x, task.y, task.z)
    if not sq or not sq:HasTree() then
        A.FJChopTree.Release(zombie, task)
        return true
    end

    if FJ.Dist(zombie:getX(), zombie:getY(), task.x + 0.5, task.y + 0.5) > 2.2 then
        A.FJChopTree.Release(zombie, task)
        return true
    end

    zombie:faceLocationF(task.x + 0.5, task.y + 0.5)

    local tool = zombie:getPrimaryHandItem()
    if not tool or not chopTag(tool) then
        tool = FJ.FindChopTool(zombie)
        if not tool then
            A.FJChopTree.Release(zombie, task)
            return true
        end
        zombie:getInventory():Remove(tool)
        zombie:setPrimaryHandItem(tool)
        task.held = tool
    end

    if zombie:getBumpType() ~= task.anim then
        zombie:setBumpType(task.anim)
    end

    local tree = sq:getTree()
    if not tree or tree:getObjectIndex() == -1 then
        A.FJChopTree.Release(zombie, task)
        return true
    end

    task.cnt = (task.cnt or 0) + 1
    if task.cnt % 30 == 0 and BanditUtils.IsController(zombie) then
        local ok, err = pcall(function() tree:WeaponHit(zombie, tool) end)
        if not ok then FJ.Log("chop hit error: " .. tostring(err)) end
    end

    return false
end

function A.FJChopTree.Release(zombie, task)
    local tool = task and task.held
    if tool then
        if zombie:getPrimaryHandItem() == tool then zombie:setPrimaryHandItem(nil) end
        zombie:getInventory():AddItem(tool)
    end
    if task then task.held = nil end
    zombie:setBumpType("Idle")
end

-- 動作超時/離開後由引擎移除任務：在 onWorking 裡給樹加冷卻，避免反覆砍同一棵
-- （超時路徑：time 到 0 時引擎同樣會走 COMPLETED，這裡沒有 onComplete，所以用 NEW 時記時間）

-- ===========================================================================
-- 給灑水壺裝水
-- ===========================================================================
A.FJFill = {}

A.FJFill.onStart = function(zombie, task)
    local item = zombie:getInventory():getItemFromType(task.itemType)
    if item then
        zombie:setPrimaryHandItem(item)
        zombie:getInventory():Remove(item)
        task.held = item
    end
    return true
end

A.FJFill.onWorking = function(zombie, task)
    if task.time <= 0 then return true end
    zombie:faceLocationF(task.x + 0.5, task.y + 0.5)
    if zombie:getBumpType() ~= task.anim then
        zombie:setBumpType(task.anim)
    end
    return false
end

A.FJFill.onComplete = function(zombie, task)
    local item = task.held
    if not item then return true end
    if not item.getUsedDelta or not item.getUseDelta then
        if zombie:getPrimaryHandItem() == item then zombie:setPrimaryHandItem(nil) end
        zombie:getInventory():AddItem(item)
        task.held = nil
        return true
    end

    local sq = FJ.Square(task.x, task.y, task.z)
    if not sq then
        zombie:setPrimaryHandItem(nil)
        zombie:getInventory():AddItem(item)
        task.held = nil
        return true
    end

    local source, available
    local objs = sq:getObjects()
    for i = 0, objs:size() - 1 do
        local o = objs:get(i)
        local amt = (o.getFluidAmount and o:getFluidAmount()) or 0
        if amt > 0 then
            source, available = o, amt
            break
        end
    end
    if not source then
        zombie:setPrimaryHandItem(nil)
        zombie:getInventory():AddItem(item)
        task.held = nil
        return true
    end

    local useDelta = item:getUseDelta()
    if not useDelta or useDelta <= 0.0001 then useDelta = 0.1 end
    local take = math.floor(((1 - item:getUsedDelta()) / useDelta) + 0.5)
    if available < take then take = available end
    local left = available - take

    if BanditUtils.IsController(zombie) then
        local player = getSpecificPlayer(0)
        if player then
            sendClientCommand(player, 'object', 'setWaterAmount',
                { x = task.x, y = task.y, z = task.z, index = source:getObjectIndex(), amount = left })
        end
    end

    if BanditUtils.IsController(zombie) then
        item:setUsedDelta(math.min(1, item:getUsedDelta() + take * useDelta))
    end
    zombie:setPrimaryHandItem(nil)
    zombie:getInventory():AddItem(item)
    task.held = nil
    pcall(function() zombie:playSound("FillBucket") end)
    return true
end

-- ===========================================================================
-- 給作物澆水
-- ===========================================================================
A.FJFarmWater = {}

A.FJFarmWater.onStart = function(zombie, task)
    local item = FJ.FindInv(zombie, task.itemType)
    if item then zombie:setPrimaryHandItem(item) end
    return true
end

A.FJFarmWater.onWorking = function(zombie, task)
    zombie:faceLocationF(task.x + 0.5, task.y + 0.5)
    if zombie:getBumpType() ~= task.anim then
        zombie:setBumpType(task.anim)
    end
    return false
end

A.FJFarmWater.onComplete = function(zombie, task)
    zombie:setPrimaryHandItem(nil)
    if not BanditUtils.IsController(zombie) then return true end

    local player = getSpecificPlayer(0)
    local farming = CFarmingSystem
    if not player or not farming or not farming.instance then return true end

    local plant = farming.instance:getLuaObjectAt(task.x, task.y, task.z)
    if not plant then return true end

    local item = FJ.FindInv(zombie, task.itemType)
    if not item or not item.getUsedDelta then return true end

    local useDelta = item:getUseDelta()
    if not useDelta or useDelta <= 0.0001 then useDelta = 0.1 end

    local waterToPour = math.max(0, (plant.waterNeeded or 0) - (plant.waterLvl or 0))
    local availableUses = math.floor((item:getUsedDelta() / useDelta) + 0.5)
    local uses = math.min(availableUses, math.ceil(waterToPour / 10))
    if uses <= 0 then return true end

    farming.instance:sendCommand(player, 'water', { x = task.x, y = task.y, z = task.z, uses = uses })
    item:setUsedDelta(math.max(0, item:getUsedDelta() - uses * useDelta))
    pcall(function() zombie:playSound("WaterCrops") end)
    return true
end

-- ===========================================================================
-- 打掃血跡（掃帚 + 漂白劑）
-- ===========================================================================
A.FJClean = {}

A.FJClean.onStart = function(zombie, task)
    local broom = FJ.FindInv(zombie, "Base.Broom")
    if not broom then return true end
    zombie:getInventory():Remove(broom)
    zombie:setPrimaryHandItem(broom)
    task.held = broom
    pcall(function() zombie:playSound("CleanBloodScrub") end)
    return true
end

A.FJClean.onWorking = function(zombie, task)
    if not zombie:getPrimaryHandItem() then
        return true
    end
    zombie:faceLocationF(task.x + 0.5, task.y + 0.5)
    if zombie:getBumpType() ~= task.anim then
        zombie:setBumpType(task.anim)
        pcall(function() zombie:playSound("CleanBloodScrub") end)
    end
    return false
end

A.FJClean.onComplete = function(zombie, task)
    if BanditUtils.IsController(zombie) then
        local sq = FJ.Square(task.x, task.y, task.z)
        local bleach = FJ.FindInv(zombie, "Base.Bleach")
        if sq and bleach then
            local amount = 0
            local fc = bleach.getFluidContainer and bleach:getFluidContainer() or nil
            if fc and fc.getAmount then amount = fc:getAmount() or 0 end
            local needed = (ZomboidGlobals and ZomboidGlobals.CleanBloodBleachAmount) or 1
            if amount >= needed then
                if fc and fc.adjustAmount then fc:adjustAmount(amount - needed) end
                sq:removeBlood(false, false)
                sq:RecalcProperties()
            end
        end
    end

    local broom = zombie:getPrimaryHandItem()
    if broom and broom:getFullType() == "Base.Broom" then
        zombie:setPrimaryHandItem(nil)
        zombie:getInventory():AddItem(broom)
        task.held = nil
    end

    FJ.SetCooldown(FJ.Get(zombie), "blood", tostring(task.x) .. ":" .. tostring(task.y) .. ":" .. tostring(task.z), 120)
    return true
end

-- ===========================================================================
-- 把揹包物品放進世界容器
-- ===========================================================================
A.FJStore = {}

A.FJStore.onStart = function(zombie, task)
    return true
end

A.FJStore.onWorking = function(zombie, task)
    zombie:faceLocationF(task.x + 0.5, task.y + 0.5)
    if zombie:getBumpType() ~= task.anim then
        zombie:setBumpType(task.anim)
    end
    return false
end

A.FJStore.onComplete = function(zombie, task)
    if not BanditUtils.IsController(zombie) then return true end
    local item = FJ.FindInv(zombie, task.itemType)
    if not item then return true end

    local sq = FJ.Square(task.x, task.y, task.z)
    if not sq then return true end

    local objs = sq:getObjects()
    for i = 0, objs:size() - 1 do
        local cont = objs:get(i):getContainer()
        if cont then
            zombie:getInventory():Remove(item)
            cont:AddItem(item)
            if isClient() and sendAddItemToContainer then sendAddItemToContainer(cont, item) end
            if cont.setDrawDirty then cont:setDrawDirty(true) end
            return true
        end
    end
    return true
end

-- ===========================================================================
-- 給作物施肥（單機路徑；多人由服務端直接處理）
-- ===========================================================================
A.FJFertilize = {}

A.FJFertilize.onStart = function(zombie, task)
    local item = FJ.FindInv(zombie, task.itemType)
    if not item then task.missing = true; return true end

    zombie:getInventory():Remove(item)
    zombie:setPrimaryHandItem(item)
    task.held = item
    return true
end

A.FJFertilize.onWorking = function(zombie, task)
    if task.missing then return true end
    zombie:faceLocationF(task.x + 0.5, task.y + 0.5)
    if zombie:getBumpType() ~= task.anim then
        zombie:setBumpType(task.anim)
    end
    return false
end

A.FJFertilize.onComplete = function(zombie, task)
    if task.missing then return true end
    if zombie.playSound then zombie:playSound("Fertilize") end

    local player = getSpecificPlayer(0)
    local sent = false
    if player and BanditUtils.IsController(zombie) and CFarmingSystem and CFarmingSystem.instance then
        sent = pcall(function()
            CFarmingSystem.instance:sendCommand(player, "fertilize", {
                x = task.x, y = task.y, z = task.z, skill = 5, compost = false,
            })
        end)
    end

    if task.held then
        zombie:setPrimaryHandItem(nil)
        local ok, err = pcall(function() zombie:getInventory():AddItem(task.held) end)
        if not ok then FJ.Log(FJ.T("cq091") .. tostring(err)) end
        if ok and sent and task.held.UseAndSync then task.held:UseAndSync() end
        task.held = nil
    end
    return true
end
