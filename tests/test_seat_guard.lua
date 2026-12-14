local update, cleared, cancelled, controller = nil, 0, 0, true
Events = { OnZombieUpdate = { Add = function(fn) update = fn end } }
local player = { sitting = true, z = 0, getX = function() return 0 end, getY = function() return 0 end,
    getZ = function(self) return self.z end, isSittingOnFurniture = function(self) return self.sitting end }
BanditPlayer = { GetPlayers = function() return { size = function() return 1 end, get = function() return player end } end,
    GetMasterPlayer = function() return player end }
local task = { action = "GoTo", x = 0, y = 0 }
local brain = {}
BanditBrain = { Get = function() return brain end }
Bandit = { GetTask = function() return task end, ClearMoveTasks = function() cleared = cleared + 1 end,
    RemoveTask = function() task = nil end, SetMoving = function() end }
BanditUtils = { IsController = function() return controller end, GetCharacterID = function() return 7 end }
local z = { x = 2, getX = function(self) return self.x end, getY = function() return 0 end, getZ = function() return 0 end,
    getVariableBoolean = function() return true end, setPath2 = function() end, setVariable = function() end,
    getPathFindBehavior2 = function() return { cancel = function() cancelled = cancelled + 1 end, reset = function() end } end }
dofile("42.22/media/lua/client/FJ_SeatGuard.lua")
FJ.IdleTask = function() return { action = "Time" } end
FJ.MoveTask = function(_, x, y, zlevel) return { action = "Move", x = x, y = y, z = zlevel } end
local free = true
function getCell() return { getGridSquare = function() return { isFree = function() return free end } end } end
local plan = FJ.SeatGuard.PlanFollow(z)
assert(plan.tasks[1].action == "Move")
local target = plan.tasks[1]
assert(target.x^2 + target.y^2 >= 16 and target.x^2 + target.y^2 <= 25)
z.x = 0
plan = FJ.SeatGuard.PlanFollow(z)
assert(plan.tasks[1].action == "Move")
target = plan.tasks[1]
assert(target.x^2 + target.y^2 >= 16 and target.x^2 + target.y^2 <= 25)
z.x = 4.5
assert(FJ.SeatGuard.PlanFollow(z).tasks[1].action == "Time")
z.x = 8
assert(FJ.SeatGuard.PlanFollow(z).tasks[1].action == "Move")
free = false
assert(FJ.SeatGuard.PlanFollow(z).tasks[1].action == "Time")
free, player.z, z.x = true, 1, 2
assert(FJ.SeatGuard.PlanFollow(z) == nil)
player.z = 0
assert(FJ.SeatGuard.NearSeated(z))
update(z)
assert(cleared == 1 and cancelled == 1)
task.x = 10
update(z)
assert(cleared == 1)
task.x, brain.hostile = 0, true
update(z)
assert(cleared == 1)
brain.hostile, player.sitting = false, false
update(z)
assert(cleared == 1 and not FJ.SeatGuard.NearSeated(z))
task, player.sitting, brain.program = { action = "GoTo", isPlayer = true, tid = 7 }, false, { name = "Companion" }
update(z)
assert(cleared == 2)
task, player.sitting = { action = "Time" }, true
update(z)
assert(task == nil)
task = { action = "GoTo", x = 0, y = 0, lock = true }
update(z)
assert(cleared == 2 and cancelled == 2)
task.lock, controller = false, false
update(z)
assert(cleared == 3 and cancelled == 2)
player.sitting = false
player.getSitOnFurnitureObject = function() return {} end
assert(FJ.SeatGuard.NearSeated(z))
task = { action = "Shoot" }
update(z)
assert(task.action == "Shoot" and cleared == 3)
player.getSitOnFurnitureObject = nil
task, brain.fj = { action = "GoTo", isPlayer = true, tid = 7 }, { job = "chop" }
update(z)
assert(cleared == 3)
print("seat guard tests passed")
