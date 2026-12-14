local handler
Events = { OnClientCommand = { Add = function(fn) handler = fn end } }
function isServer() return true end
function isClient() return false end
local zombie = {}
local list = { size = function() return 1 end, get = function(_, i) assert(i == 0); return zombie end }
function getCell() return { getZombieList = function() return list end } end
local roster = { [42] = { id = 42, program = { name = "Looter", stage = "Main" } } }
function GetBanditClusterData(id) assert(id == 42); return roster end
BanditUtils = { GetZombieID = function(z) assert(z == zombie); return 42 end }
BanditBrain = {
    Get = function(z) return z.brain end,
    Update = function(z, brain) z.brain = brain end,
}
local sent = {}
function sendServerCommand(...) sent[#sent + 1] = { ... } end
FJ = { jobNames = { chop = "cq054", follow = "cq013" }, T = function(key) return key end }
local player = {
    getOnlineID = function() return 7 end,
    getX = function() return 100.8 end,
    getY = function() return 200.7 end,
    getZ = function() return 0 end,
    getUsername = function() return "tester" end,
}
dofile("42.22/media/lua/server/FJ_ServerJobs.lua")
assert(handler)
handler("CompanionJobs", "Recruit", player, { id = 42 })
assert(roster[42].master == 7 and roster[42].program.name == "Companion")
assert(roster[42].fj.job == "follow" and roster[42].fj.home.x == 100)
handler("CompanionJobs", "SetJob", player, { id = 42, job = "chop", x = 101, y = 202, z = 0 })
assert(roster[42].fj.job == "chop" and roster[42].fj.home.y == 202)
assert(sent[#sent - 2][1] == "Commands" and sent[#sent - 2][2] == "UpdateBanditPart")
assert(sent[#sent - 1][1] == "CompanionJobs" and sent[#sent - 1][2] == "ResetTasks")
handler("CompanionJobs", "SetJob", player, { id = 42, job = "invalid" })
assert(roster[42].fj.job == "chop")
handler("CompanionJobs", "SetHome", player, { id = 42, x = "bad", y = 1, z = 0 })
assert(roster[42].fj.home.x == 101)
handler("CompanionJobs", "Dismiss", player, { id = 42 })
assert(roster[42].program.name == "Looter" and roster[42].fj.job == nil)
print("server command tests passed")
