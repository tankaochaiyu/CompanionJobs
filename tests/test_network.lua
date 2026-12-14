local handler
Events = { OnServerCommand = { Add = function(fn) handler = fn end } }
local zombie = {}
local cleared, stationary, scans = 0, 0, 0
BanditZombie = { GetInstanceById = function(id) if id == 42 then return zombie end end }
Bandit = {
    ClearTasks = function(z) assert(z == zombie); cleared = cleared + 1 end,
    ForceStationary = function(z, value) assert(z == zombie and value == false); stationary = stationary + 1 end,
}
FJ = { Scan = { Clear = function() scans = scans + 1 end } }
dofile("42.22/media/lua/client/FJ_Net.lua")
assert(handler)
handler("Other", "ResetTasks", { id = 42 })
assert(cleared == 0 and scans == 0)
handler("CompanionJobs", "ResetTasks", { id = 42 })
assert(cleared == 1 and stationary == 1 and scans == 1)
handler("CompanionJobs", "ResetTasks", { id = 99 })
assert(cleared == 1 and stationary == 1 and scans == 2)
print("network reset tests passed")
