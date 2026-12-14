local weapon, tool = {}, {}
local count = 0
local inventory = { AddItem = function(_, item) assert(item == tool); count = count + 1 end }
local zombie = { hand = weapon, getInventory = function() return inventory end,
    getPrimaryHandItem = function(self) return self.hand end,
    setPrimaryHandItem = function(self, item) self.hand = item end }
local brain = { tasks = {} }
FJ = { Brain = function() return brain end }
dofile("42.22/media/lua/shared/FJ_Actions.lua")
FJ.CancelWorkTask(zombie)
assert(zombie.hand == weapon and count == 0)
brain.tasks[1] = { action = "FJFill" }
FJ.CancelWorkTask(zombie)
assert(zombie.hand == weapon and count == 0)
brain.tasks[1].held = tool
zombie.hand = tool
FJ.CancelWorkTask(zombie)
assert(zombie.hand == nil and count == 1 and brain.tasks[1].held == nil)
FJ.CancelWorkTask(zombie)
assert(count == 1)
brain.tasks[1].held = tool
zombie.hand = weapon
FJ.CancelWorkTask(zombie)
assert(zombie.hand == weapon and count == 2)
print("cancel task tests passed")
