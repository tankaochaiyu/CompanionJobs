local controller, fail, sent, used = true, false, 0, 0
local item = { UseAndSync = function() used = used + 1 end }
local inventory = {
    Remove = function(_, value) assert(value == item) end,
    AddItem = function(_, value) assert(value == item) end,
}
local zombie = {
    getInventory = function() return inventory end,
    setPrimaryHandItem = function(self, value) self.hand = value end,
    playSound = function() end,
}
FJ = { FindInv = function() return item end, Log = function() end, T = function() return "" end }
BanditUtils = { IsController = function() return controller end }
function getSpecificPlayer() return {} end
CFarmingSystem = { instance = { sendCommand = function(_, _, command)
    assert(command == "fertilize")
    if fail then error("send failed") end
    sent = sent + 1
end } }
dofile("42.22/media/lua/shared/FJ_Actions.lua")
local function run()
    local task = { itemType = "Base.Fertilizer", x = 1, y = 2, z = 0 }
    assert(ZombieActions.FJFertilize.onStart(zombie, task))
    assert(ZombieActions.FJFertilize.onComplete(zombie, task))
    assert(zombie.hand == nil and task.held == nil)
end
run()
assert(sent == 1 and used == 1)
controller = false
run()
assert(sent == 1 and used == 1)
controller, fail = true, true
run()
assert(sent == 1 and used == 1)
print("fertilizer action tests passed")
