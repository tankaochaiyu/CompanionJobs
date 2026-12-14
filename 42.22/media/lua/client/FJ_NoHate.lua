--[[--------------------------------------------------------------------------
    Companion Jobs - 友軍誤傷不記仇
    原版 Bandits 的 BanditPlayer.CheckFriendlyFire：
    玩家打中友軍後，周圍 12 格內看得見攻擊者的友軍都會 brain.hostileP = true 並轉成 Bandit 程式追殺玩家。
    這裡在“攻擊者是真玩家”時直接短路，使友軍（以及目擊者）不會因為玩家攻擊而敵對。
--------------------------------------------------------------------------]]

FJ = FJ or {}
FJ.NoHate = true -- 設為 false 可恢復原版“打友軍會翻臉”的行為

local function install()
    if not BanditPlayer or not BanditPlayer.CheckFriendlyFire then return false end
    if BanditPlayer.__fjNoHate then return true end

    local orig = BanditPlayer.CheckFriendlyFire
    BanditPlayer.CheckFriendlyFire = function(bandit, attacker)
        if FJ.NoHate and attacker and instanceof(attacker, "IsoPlayer") and not attacker:isNpc() then
            return
        end
        return orig(bandit, attacker)
    end

    BanditPlayer.__fjNoHate = true
    return true
end

Events.OnGameStart.Add(function()
    if install() then FJ.Log(FJ.T("cq033")) end
end)
install()
