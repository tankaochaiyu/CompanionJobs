local event = { Add = function() end }
Events = { OnGameStart = event }
local mode, job, fail, logs = false, "chop", false, 0
local companion = {}
Bandit = { HasTask = function() return false end, ForceStationary = function() end }
ZombiePrograms = { Companion = { Main = function() return { status = true, next = "Main", tasks = {} } end } }
FJ = {
    version = "test", Scan = { Clear = function() end, Get = function() return {} end },
    Jobs = { Run = function(_, _, _, tasks) if fail then error("test error") end; tasks[1] = { action = "Move" } end },
    IsCompanion = function() return true end,
    IsMultiplayer = function() return mode end,
    Get = function() return { job = job, mem = {} } end,
    IdleTask = function() return { action = "Time", anim = "Idle" } end,
    T = function() return "" end, Log = function() logs = logs + 1 end,
    Now = function() return 1000 end,
}
dofile("42.22/media/lua/client/FJ_Hooks.lua")
for _, mp in ipairs({ false, true }) do
    mode = mp
    local plan = FJ.Plan(companion)
    assert(plan and plan.tasks[1].action == "Move")
end
job = "follow"
assert(FJ.Plan(companion) == nil)
FJ.SeatGuard = { PlanFollow = function() return { status = true, next = "Main", tasks = { { action = "Move" } } } end }
assert(FJ.Plan(companion).tasks[1].action == "Move")
job = "auto"
FJ.Jobs.Run = function() end
assert(FJ.Plan(companion).tasks[1].action == "Move")
FJ.SeatGuard = nil
FJ.Jobs.Run = function(_, _, _, tasks) if fail then error("test error") end; tasks[1] = { action = "Move" } end
job, fail = "chop", true
local plan = FJ.Plan(companion)
assert(plan and plan.tasks[1].anim == "Idle")
FJ.Scan.Get = function() return nil end
plan = FJ.Plan(companion)
assert(plan and plan.tasks[1].anim == "Idle")
print("planner tests passed")
