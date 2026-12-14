--[[--------------------------------------------------------------------------
    Companion Jobs - 上車跟隨（client）

    原版 Bandits 42.x 裡「玩家上車 -> 同伴上車 / 玩家下車 -> 同伴下車」的程式碼
    被作者整段註釋掉了（ZPCompanion.Main 第 82-403 行），沙盒開關
    General_EnterVehicles 也因此無效。這裡按同樣的思路重新實現：
    只對「跟隨我」的同伴生效，幹活中的同伴繼續留在工作區。
--------------------------------------------------------------------------]]

FJ = FJ or {}
FJ.Vehicle = FJ.Vehicle or {}

local function idlePlan()
    return { status = true, next = "Main", tasks = { { action = "Time", anim = "Idle", time = 60 } } }
end

--- 返回上車/下車的計劃；沒有可做的事返回 nil（交給原版跟隨邏輯）
function FJ.Vehicle.Plan(bandit, fj)
    if not fj or fj.noVehicle then return nil end
    if not BanditPlayer or not BanditPlayer.GetMasterPlayer then return nil end

    local master = BanditPlayer.GetMasterPlayer(bandit)
    if not master or not master.getVehicle then return nil end

    local vehicle = master:getVehicle()
    local bveh = nil
    if bandit.getVehicle then bveh = bandit:getVehicle() end

    if vehicle then
        -- 已經在車裡了：保持待命（Bandits 在車裡會跳過 AI 迴圈）
        if bveh then return idlePlan() end
        if vehicle.isRemovedFromWorld and vehicle:isRemovedFromWorld() then return nil end

        local vx, vy, vz = vehicle:getX(), vehicle:getY(), vehicle:getZ()
        local d = FJ.Dist(bandit:getX(), bandit:getY(), vx, vy)
        local dz = math.abs(bandit:getZ() - vz)

        -- 還沒到車邊：先走過去
        if d > 2.5 or dz > 0.8 then
            Bandit.ForceStationary(bandit, false)
            return { status = true, next = "Main",
                     tasks = { FJ.MoveTask(bandit, vx, vy, vz, d > 25 and "Run" or "Walk") } }
        end

        -- 剛失敗過就等一會兒，避免每 tick 刷報錯
        if fj.vehicleFail and FJ.Now() < fj.vehicleFail then return idlePlan() end

        for seat = 1, 10 do
            if vehicle:isSeatInstalled(seat) and not vehicle:isSeatOccupied(seat) then
                local ok = pcall(function()
                    bandit:enterVehicle(vehicle, seat, Vector3f.new(0, 0, 1))
                    bandit:playSound("VehicleDoorOpen")
                end)
                if not ok then
                    fj.vehicleFail = FJ.Now() + 60000
                    FJ.Log("enterVehicle failed, retry in 60s")
                    return nil
                end
                fj.vehicleFail = nil
                FJ.Log("companion boarded seat " .. tostring(seat))
                return idlePlan()
            end
        end
        return idlePlan()
    end

    -- 玩家下車：同伴也下車
    if bveh then
        if fj.vehWindow and FJ.Vehicle.Combat and FJ.Vehicle.Combat.SetWindow then
            pcall(FJ.Vehicle.Combat.SetWindow, bandit, bveh, false)
        end
        pcall(function()
            bandit:setVariable("BanditImmediateAnim", true)
            bveh:exit(bandit)
            bandit:playSound("VehicleDoorClose")
        end)
        Bandit.ForceStationary(bandit, false)
        return idlePlan()
    end

    return nil
end
