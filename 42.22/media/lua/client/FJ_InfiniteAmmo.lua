FJ = FJ or {}
local weaponSlots = { "primary", "secondary" }

function FJ.RefillAmmo(zombie)
    if not zombie or not BanditBrain or not BanditBrain.Get then return end
    if zombie.getVariableBoolean and not zombie:getVariableBoolean("Bandit") then return end
    local brain = BanditBrain.Get(zombie)
    if not brain or brain.hostile or brain.hostileP or not brain.weapons then return end
    for _, slot in ipairs(weaponSlots) do
        local weapon = brain.weapons[slot]
        if weapon and weapon.name then
            if weapon.type == "mag" and (tonumber(weapon.magCount) or 0) < 1 then
                weapon.magCount = 1
            elseif weapon.type == "nomag" and (tonumber(weapon.ammoCount) or 0) < 1 then
                weapon.ammoCount = math.max(1, tonumber(weapon.ammoSize) or 1)
            end
        end
    end
end

Events.OnZombieUpdate.Add(FJ.RefillAmmo)
