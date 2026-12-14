--[[--------------------------------------------------------------------------
    Companion Jobs - 友軍不嚇人（client）

    Bandits 的 NPC 繼承自 IsoZombie，原版“看見殭屍會恐慌”的邏輯會把友軍
    Bandit 也算成殭屍，導致玩家一靠近同伴就狂漲恐慌（Panic）。
    Bandits 自帶一份 PanicHandler，但被作者禁用（BanditPlayer.lua:146 直接 return，
    :223 的註冊也被註釋）。

    這裡做同樣的事情，但更溫和：
      * 只有當玩家附近“沒有真正的殭屍/敵對 Bandit、只有友好 Bandit”時，
        才把恐慌增長率清零、並把當前恐慌歸零；
      * 一旦出現真殭屍或敵對 Bandit，立刻恢復原版恐慌；
      * FJ.NoFriendlyFear = false 可整體關閉。
--------------------------------------------------------------------------]]

FJ = FJ or {}

--- 是否抑制“只因友軍而產生的恐慌”
FJ.NoFriendlyFear = true

local original = nil

local function restore(bodyDamage)
    if original ~= nil and bodyDamage and bodyDamage.setPanicIncreaseValue then
        bodyDamage:setPanicIncreaseValue(original)
    end
end

local frame = 0

local function tick()
    if isServer and isServer() then return end

    -- 每 6 幀檢查一次就夠了，降低每幀開銷
    frame = frame + 1
    if frame % 6 ~= 0 then return end

    local player = getSpecificPlayer(0)
    if not player or player:isDead() then return end

    local bodyDamage = player:getBodyDamage()
    if not bodyDamage or not bodyDamage.setPanicIncreaseValue then return end

    if original == nil then
        if not bodyDamage.getPanicIncreaseValue then return end
        local ok, value = pcall(function() return bodyDamage:getPanicIncreaseValue() end)
        if not (ok and value) then return end
        original = value
    end

    if not FJ.NoFriendlyFear then
        restore(bodyDamage)
        return
    end

    local px, py = player:getX(), player:getY()

    -- B42 的 IsoPlayer 沒有 getSeeNearbyCharacterDistance()（B41 才有），
    -- 這裡用固定 12 格，避免每幀 pcall 一個不存在的方法把 console 刷爆
    local radius = 12.0

    local anyNear = false
    local onlyFriendlies = true

    if BanditZombie and BanditZombie.CacheLight then
        for _, entry in pairs(BanditZombie.CacheLight) do
            if entry and entry.x then
                local dist = math.abs(entry.x - px) + math.abs(entry.y - py)
                if dist <= radius then
                    anyNear = true
                    local brain = entry.brain
                    if brain and not brain.hostile and not brain.hostileP then
                        -- 友好 Bandit：不嚇人
                    else
                        -- 真殭屍（沒有 brain）或敵對 Bandit
                        onlyFriendlies = false
                        break
                    end
                end
            end
        end
    end

    if anyNear and onlyFriendlies then
        bodyDamage:setPanicIncreaseValue(0.0)
        -- 已經漲上去的恐慌也一併壓回去（原版 Bandits 的 PanicHandler 也是這樣做的）
        if CharacterStat and CharacterStat.PANIC then
            local stats = player:getStats()
            if stats and stats.set then
                -- 只有真的漲起來才寫入：Stats:set 每幀呼叫會讓疲勞/耐力等
                -- 派生數值一直被重算，產生不必要的抖動
                local current
                if stats.get then
                    local ok, value = pcall(function() return stats:get(CharacterStat.PANIC) end)
                    if ok then current = value end
                end
                if current == nil or current > 0 then
                    pcall(function() stats:set(CharacterStat.PANIC, 0) end)
                end
            end
        end
    else
        restore(bodyDamage)
    end
end

--- 包一層 pcall：單幀出錯只記錄一次，避免刷爆 console
local function tickSafe()
    local ok, err = pcall(tick)
    if not ok and not FJ._calmErr then
        FJ._calmErr = true
        FJ.Log(FJ.T("cq001") .. tostring(err))
    end
end

Events.OnPlayerUpdate.Add(tickSafe)
if Events.OnGameEnd then
    Events.OnGameEnd.Add(function() original = nil end)
end

FJ.Log(FJ.T("cq002"))
