local controller = true
local plant = { waterNeeded = 60, waterLvl = 35 }
local item = { amount = 0.5 }
function item:getUsedDelta() return self.amount end
function item:getUseDelta() return 0.1 end
function item:setUsedDelta(value) self.amount = value end
local zombie = { hand = item }
function zombie:setPrimaryHandItem(value) self.hand = value end
function zombie:playSound() end
local sent
CFarmingSystem = { instance = {
    getLuaObjectAt = function() return plant end,
    sendCommand = function(_, _, command, args) assert(command == "water"); sent = args end,
} }
BanditUtils = { IsController = function() return controller end }
function getSpecificPlayer() return {} end
FJ = { FindInv = function() return item end }
dofile("42.22/media/lua/shared/FJ_Actions.lua")
local task = { x = 1, y = 2, z = 0, itemType = "Base.WateredCan" }
assert(ZombieActions.FJFarmWater.onComplete(zombie, task))
assert(sent.uses == 3 and math.abs(item.amount - 0.2) < 0.00001 and zombie.hand == nil)
controller, sent, zombie.hand = false, nil, item
assert(ZombieActions.FJFarmWater.onComplete(zombie, task))
assert(sent == nil and math.abs(item.amount - 0.2) < 0.00001 and zombie.hand == nil)
print("water action tests passed")
