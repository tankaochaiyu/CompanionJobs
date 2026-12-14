FJ = FJ or {}
FJ.SeatGuard = FJ.SeatGuard or {}
local G = FJ.SeatGuard
local rotations = {
    { 1, 0 }, { 0.707107, 0.707107 }, { 0.707107, -0.707107 },
    { 0, 1 }, { 0, -1 }, { -0.707107, 0.707107 },
    { -0.707107, -0.707107 }, { -1, 0 },
}

local function seated(player)
    if not player then return false end
    if player.isSittingOnFurniture and player:isSittingOnFurniture() then return true end
    return player.getSitOnFurnitureObject and player:getSitOnFurnitureObject() ~= nil
end

function G.PlanFollow(zombie)
    if not BanditPlayer or not BanditPlayer.GetMasterPlayer then return nil end
    local master = BanditPlayer.GetMasterPlayer(zombie)
    if not master or math.abs(master:getZ() - zombie:getZ()) >= 1 then return nil end
    local px, py, pz = master:getX(), master:getY(), master:getZ()
    local dx, dy = zombie:getX() - px, zombie:getY() - py
    local distance = math.sqrt(dx * dx + dy * dy)
    if distance >= 4 and distance <= 5 then
        return { status = true, next = "Main", tasks = { FJ.IdleTask(zombie) } }
    end
    if distance < 0.01 then
        local id = FJ.IdOf and tonumber(FJ.IdOf(zombie)) or 0
        local direction = rotations[(math.floor(math.abs(id)) % #rotations) + 1]
        dx, dy, distance = direction[1], direction[2], 1
    end
    local ux, uy = dx / distance, dy / distance
    local cell = getCell()
    if not cell then return nil end
    local best, bestDistance
    for _, rotation in ipairs(rotations) do
        local rx = ux * rotation[1] - uy * rotation[2]
        local ry = ux * rotation[2] + uy * rotation[1]
        local x, y = math.floor(px + rx * 4.5) + 0.5, math.floor(py + ry * 4.5) + 0.5
        local square = cell:getGridSquare(math.floor(x), math.floor(y), math.floor(pz))
        local fromMaster = math.sqrt((x - px)^2 + (y - py)^2)
        if square and square:isFree(false) and fromMaster >= 4 and fromMaster <= 5 then
            local d = (x - zombie:getX())^2 + (y - zombie:getY())^2
            if not bestDistance or d < bestDistance then best, bestDistance = { x = x, y = y }, d end
        end
    end
    if not best then return { status = true, next = "Main", tasks = { FJ.IdleTask(zombie) } } end
    return { status = true, next = "Main", tasks = { FJ.MoveTask(zombie, best.x, best.y, pz, distance > 20 and "Run" or "Walk") } }
end

function G.NearSeated(zombie, task)
    if not BanditPlayer or not BanditPlayer.GetPlayers then return false end
    local players = BanditPlayer.GetPlayers()
    if not players then return false end
    local x, y, z = zombie:getX(), zombie:getY(), zombie:getZ()
    for i = 0, players:size() - 1 do
        local player = players:get(i)
        if seated(player) and math.abs(player:getZ() - z) < 1 then
            local dx, dy = player:getX() - x, player:getY() - y
            if dx * dx + dy * dy < 9 then
                if not task then return true end
                if type(task.x) == "number" and type(task.y) == "number" then
                    local tx, ty = task.x - player:getX(), task.y - player:getY()
                    if tx * tx + ty * ty < 2.25 then return true end
                end
            end
        end
    end
    return false
end

function G.Update(zombie)
    if not zombie or not zombie:getVariableBoolean("Bandit") or not BanditBrain or not Bandit then return end
    local brain = BanditBrain.Get(zombie)
    if not brain or brain.hostile or brain.hostileP then return end
    local task = Bandit.GetTask(zombie)
    if task and not task.lock and task.action == "Time" and brain.program
        and brain.program.name == "Companion" and (not brain.fj or not brain.fj.job or brain.fj.job == "follow")
        and BanditPlayer and BanditPlayer.GetMasterPlayer then
        local master = BanditPlayer.GetMasterPlayer(zombie)
        if seated(master) and math.abs(master:getZ() - zombie:getZ()) < 1 then
            local dx, dy = master:getX() - zombie:getX(), master:getY() - zombie:getY()
            if dx * dx + dy * dy < 16 then Bandit.RemoveTask(zombie); return end
        end
    end
    if not task or task.lock or (task.action ~= "Move" and task.action ~= "GoTo") then return end
    local blocksSeat = G.NearSeated(zombie, task)
    local followsTooClose = false
    local job = brain.fj and brain.fj.job
    if task.isPlayer and brain.program and brain.program.name == "Companion"
        and (not job or job == "follow" or job == "auto")
        and BanditPlayer and BanditPlayer.GetMasterPlayer and BanditUtils and BanditUtils.GetCharacterID then
        local master = BanditPlayer.GetMasterPlayer(zombie)
        if master and task.tid == BanditUtils.GetCharacterID(master) and math.abs(master:getZ() - zombie:getZ()) < 1 then
            local dx, dy = master:getX() - zombie:getX(), master:getY() - zombie:getY()
            followsTooClose = dx * dx + dy * dy <= 25
        end
    end
    if not blocksSeat and not followsTooClose then return end
    Bandit.ClearMoveTasks(zombie)
    Bandit.SetMoving(zombie, false)
    if not BanditUtils or not BanditUtils.IsController or BanditUtils.IsController(zombie) then
        local finder = zombie:getPathFindBehavior2()
        if finder then finder:cancel(); finder:reset() end
        zombie:setPath2(nil)
        zombie:setVariable("bPathfind", false)
        zombie:setVariable("bMoving", false)
    end
end

Events.OnZombieUpdate.Add(G.Update)
