local hour, hasLog = 22, true
function getGameTime() return { getHour = function() return hour end } end
FJ = {
    WORK_RADIUS = 30,
    Jobs = {},
    Dist = function(x1, y1, x2, y2) return math.sqrt((x1-x2)^2 + (y1-y2)^2) end,
    OnCooldown = function() return false end,
    FindInv = function() if hasLog then return {} end end,
}
local bandit = { getX = function() return 0 end, getY = function() return 0 end, getZ = function() return 0 end }
local fj = { home = { x = 0, y = 0, z = 0 }, mem = {} }
local data = { fires = { { x = 0, y = 0, z = 0, fire = { fuelAmt = 0, isLit = false } } },
    containers = { { x = 1, y = 0, z = 0, cont = { getItemCountFromTypeRecurse = function() return 1 end } } } }
dofile("42.22/media/lua/shared/FJ_Jobs.lua")
local tasks = {}
FJ.Jobs.Campfire(bandit, fj, data, tasks)
assert(#tasks == 1 and tasks[1].action == "FJCampfire")
tasks, hasLog = {}, false
FJ.Jobs.Campfire(bandit, fj, data, tasks)
assert(#tasks == 1 and tasks[1].action == "FJFetchLog")
tasks, hour = {}, 12
FJ.Jobs.Campfire(bandit, fj, data, tasks)
assert(#tasks == 0)
print("campfire planner tests passed")
