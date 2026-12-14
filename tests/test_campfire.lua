local controlled, removed, commands = true, 0, {}
local log = {}
local fire = { fuelAmt = 0, isLit = false }
local system = {
    getLuaObjectAt = function() return fire end,
    sendCommand = function(_, _, command, args) commands[#commands + 1] = { command, args } end,
}
CCampfireSystem = { instance = system }
BanditUtils = { IsController = function() return controlled end }
function getSpecificPlayer() return {} end
local zombie = { getInventory = function() return { Remove = function(_, item) assert(item == log); removed = removed + 1 end } end }
FJ = { FindInv = function() return log end, Get = function() return {} end, SetCooldown = function() end }
dofile("42.22/media/lua/shared/FJ_Actions.lua")
local task = { x = 1, y = 2, z = 0 }
local fetched = 0
ZombieActions.TakeFromContainer = { onComplete = function() fetched = fetched + 1; return true end }
assert(ZombieActions.FJFetchLog.onComplete(zombie, task) and fetched == 1)
assert(ZombieActions.FJCampfire.onComplete(zombie, task))
assert(removed == 1 and #commands == 2 and commands[1][1] == "addFuel" and commands[1][2].fuelAmt == 360 and commands[2][1] == "lightFire")
controlled = false
assert(ZombieActions.FJFetchLog.onComplete(zombie, task) and fetched == 1)
assert(ZombieActions.FJCampfire.onComplete(zombie, task))
assert(removed == 1 and #commands == 2)
controlled = true
fire.fuelAmt = 100
FJ.FindInv = function() return nil end
assert(ZombieActions.FJCampfire.onComplete(zombie, task))
assert(removed == 1 and #commands == 3 and commands[3][1] == "lightFire")
print("campfire action tests passed")
