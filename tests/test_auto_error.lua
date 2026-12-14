local cooldowns, logs = {}, 0
FJ = {
    OnCooldown = function(_, _, key) return cooldowns[key] ~= nil end,
    SetCooldown = function(_, _, key, seconds) cooldowns[key] = seconds end,
    Log = function() logs = logs + 1 end,
}
dofile("42.22/media/lua/shared/FJ_Jobs.lua")
FJ.Jobs.Campfire = function() end
FJ.Jobs.Generator = function(_, _, _, tasks)
    tasks[#tasks + 1] = { action = "Move" }
    tasks[#tasks + 1] = { action = "Incomplete" }
    error("test failure")
end
FJ.Jobs.Farm = function(_, _, _, tasks) tasks[#tasks + 1] = { action = "Farm" } end
local tasks, fj = {}, { mem = {} }
FJ.Jobs.Auto({}, fj, {}, tasks)
assert(#tasks == 1 and tasks[1].action == "Farm")
assert(cooldowns.generator == 60 and logs == 1 and fj.mem.autoJob == "farm")
print("automatic job error tests passed")
