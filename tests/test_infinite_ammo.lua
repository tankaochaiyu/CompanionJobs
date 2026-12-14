local handler
Events = { OnZombieUpdate = { Add = function(fn) handler = fn end } }
BanditBrain = { Get = function(z) return z.brain end }
dofile("42.22/media/lua/client/FJ_InfiniteAmmo.lua")
local z = { brain = { weapons = { primary = { name = "gun", type = "mag", magCount = 0 }, secondary = { name = "revolver", type = "nomag", ammoCount = 0, ammoSize = 6 } } } }
handler(z)
assert(z.brain.weapons.primary.magCount == 1 and z.brain.weapons.secondary.ammoCount == 6)
z.brain.hostile = true
z.brain.weapons.primary.magCount = 0
handler(z)
assert(z.brain.weapons.primary.magCount == 0)
z.brain.hostile, z.brain.hostileP = false, true
handler(z)
assert(z.brain.weapons.primary.magCount == 0)
handler({})
print("infinite ammo tests passed")
