--[[--------------------------------------------------------------------------
    Companion Jobs (友軍自動幹活) - 公共定義與工具函式
--------------------------------------------------------------------------]]

FJ = FJ or {}

FJ.version = "1.8.3"
FJ.MOD_ID = "CompanionJobs"
FJ.SCAN_RADIUS = 22
FJ.SCAN_TTL = 6000
FJ.WORK_RADIUS = 30
--- 「跟隨我」的同伴是否跟著玩家上車/下車（原版 Bandits 這段邏輯被註釋掉了）
FJ.VehicleFollow = true

--- 多人（含專用伺服器）：幹活決策由服務端負責，客戶端只負責顯示與本地動畫
FJ.IsMultiplayer = function()
    if not BanditUtils or not BanditUtils.GetGameMode then return false end
    return BanditUtils.GetGameMode() == "Multiplayer"
end

--- 友軍的持久 id（brain.id，缺失時退回持久外觀 id）
function FJ.IdOf(bandit)
    if not bandit then return nil end
    local brain = FJ.Brain(bandit)
    if brain and brain.id then return brain.id end
    if BanditUtils and BanditUtils.GetZombieID then
        local ok, id = pcall(BanditUtils.GetZombieID, bandit)
        if ok then return id end
    end
    return nil
end

FJ.jobs = { "auto", "chop", "farm", "fertilize", "fish", "forage", "clean", "generator", "haul", "guard", "follow" }

FJ.jobNames = {
    auto      = "cq092",
    chop      = "cq054",
    farm      = "cq093",
    fertilize = "cq094",
    fish      = "cq057",
    forage    = "cq058",
    clean     = "cq059",
    generator = "cq060",
    haul      = "cq095",
    guard     = "cq096",
    follow    = "cq013",
}

FJ.jobHints = {
    chop      = "cq097",
    farm      = "cq098",
    fertilize = "cq099",
    clean     = "cq100",
    generator = "cq101",
    haul      = "cq102",
    fish      = "cq103",
    forage    = "cq104",
    guard     = "cq105",
}

--- 延遲翻譯：目前顯示才取字，避免 Lua 載入時 Translate JSON 還未就緒。
function FJ.JobName(job)
    local key = FJ.jobNames[job]
    if key then return FJ.T(key) end
    return nil
end

function FJ.JobHint(job)
    local key = FJ.jobHints[job]
    if key then return FJ.T(key) end
    return nil
end


local IDLE_ANIMS = { "ShiftWeight", "Cough", "ChewNails", "Smoke", "PullAtCollar", "Sneeze", "WipeBrow", "WipeHead" }

function FJ.Log(msg)
    print("[CompanionJobs] " .. tostring(msg))
end

function FJ.Now()
    if getTimestampMs then return getTimestampMs() end
    return getTimestamp() * 1000
end

function FJ.Dist(x1, y1, x2, y2)
    local dx, dy = x1 - x2, y1 - y2
    return math.sqrt(dx * dx + dy * dy)
end

function FJ.Square(x, y, z)
    if not x or not y or not z then return nil end
    local cell = getCell()
    if not cell then return nil end
    return cell:getGridSquare(math.floor(x), math.floor(y), math.floor(z))
end

function FJ.Brain(bandit)
    if not bandit then return nil end
    if not BanditBrain or not BanditBrain.Get then return nil end
    return BanditBrain.Get(bandit)
end

--- 取（並初始化）本模組掛在 brain 上的狀態表
function FJ.Get(bandit)
    local brain = FJ.Brain(bandit)
    if not brain then return nil end
    if type(brain.fj) ~= "table" then brain.fj = {} end
    local fj = brain.fj
    if type(fj.mem) ~= "table" then fj.mem = {} end
    return fj
end

--- 是否“已招募的友軍”（可被玩家指揮的同伴）
function FJ.IsCompanion(bandit)
    local brain = FJ.Brain(bandit)
    if not brain then return false end
    if brain.hostile or brain.hostileP then return false end
    local program = brain.program
    if not program or not program.name then return false end
    return program.name == "Companion" or program.name == "CompanionGuard"
end

function FJ.IsFriendly(bandit)
    local brain = FJ.Brain(bandit)
    if not brain then return false end
    return not (brain.hostile or brain.hostileP)
end

--- 把任意友好 bandit 招募為同伴（等同原版右鍵 Join Me!）
function FJ.Recruit(bandit)
    local brain = FJ.Brain(bandit)
    if not brain then return false end
    if brain.hostile or brain.hostileP then return false end
    local player = getSpecificPlayer(0)
    if not player then return false end
    brain.master = BanditUtils.GetCharacterID(player)
    Bandit.SetProgram(bandit, "Companion")
    if BanditBrain and BanditBrain.Update then BanditBrain.Update(bandit, brain) end
    if Bandit.ForceSyncPart then
        Bandit.ForceSyncPart(bandit, { id = brain.id, master = brain.master, program = brain.program })
    end
    FJ.Say(bandit, FJ.T("cq106"), 0.8, 0.95, 0.8)
    return true
end

--- 解除同伴身份（變回拾荒者）
function FJ.Dismiss(bandit)
    local brain = FJ.Brain(bandit)
    if not brain then return false end
    Bandit.SetProgram(bandit, "Looter")
    if BanditBrain and BanditBrain.Update then BanditBrain.Update(bandit, brain) end
    if Bandit.ForceSyncPart then
        Bandit.ForceSyncPart(bandit, { id = brain.id, master = brain.master, program = brain.program })
    end
    FJ.Say(bandit, FJ.T("cq107"), 0.9, 0.85, 0.7)
    return true
end

--- 讓 NPC 說話（頭頂聊天行）。節流，避免刷屏。
function FJ.Say(bandit, text, r, g, b)
    if not bandit or not text then return end
    local fj = FJ.Get(bandit)
    local now = FJ.Now()
    if fj then
        if fj.sayT and now - fj.sayT < 4000 then return end
        fj.sayT = now
    end
    if bandit.addLineChatElement then
        bandit:addLineChatElement(text, r or 0.75, g or 0.95, b or 0.7)
    end
end

--- “缺東西”的提示，單獨限流
function FJ.Need(bandit, msg)
    local fj = FJ.Get(bandit)
    if not fj then return end
    local now = FJ.Now()
    if fj.needT and now - fj.needT < 15000 then return end
    fj.needT = now
    local jobName = FJ.JobName(fj.job) or FJ.T("cq108")
    FJ.Say(bandit, "[" .. jobName .. "]" .. msg, 0.95, 0.85, 0.5)
end

--- 在 NPC 揹包裡找物品：先按完整型別，再退回短型別
function FJ.FindInv(bandit, fullType)
    if not bandit or not fullType then return nil end
    local inv = bandit:getInventory()
    if not inv then return nil end
    local item = nil
    if inv.getFirstTypeRecurse then item = inv:getFirstTypeRecurse(fullType) end
    if not item and inv.getItemFromType then item = inv:getItemFromType(fullType) end
    if not item and inv.getFirstTypeRecurse then
        local short = fullType:match("^[%w_]+%.(.+)$")
        if short then item = inv:getFirstTypeRecurse(short) end
    end
    return item
end

function FJ.CountInv(bandit, fullType)
    local inv = bandit and bandit:getInventory()
    if not inv then return 0 end
    local n = 0
    local items = inv:getItems()
    for i = 0, items:size() - 1 do
        if items:get(i):getFullType() == fullType then n = n + 1 end
    end
    return n
end

--- 在 NPC 揹包裡找“能砍樹”的工具（帶 CHOP_TREE 標籤）
function FJ.FindChopTool(bandit)
    local inv = bandit and bandit:getInventory()
    if not inv or not ItemTag or not ItemTag.CHOP_TREE then return nil end
    local items = inv:getItems()
    for i = 0, items:size() - 1 do
        local item = items:get(i)
        if item:hasTag(ItemTag.CHOP_TREE) then return item end
    end
    return nil
end

function FJ.MoveTask(bandit, x, y, z, walkType)
    local d = FJ.Dist(bandit:getX(), bandit:getY(), x, y)
    if walkType == nil then walkType = "Walk" end
    return BanditUtils.GetMoveTask(0, x, y, z, walkType, d, false)
end

function FJ.IdleTask(bandit)
    return { action = "Time", anim = IDLE_ANIMS[ZombRand(#IDLE_ANIMS) + 1], time = 120 + ZombRand(180) }
end

--- 從玩家揹包把某類物品轉給友軍（玩家必須在 12 格內）
function FJ.GiveFromPlayer(bandit, fullType, cnt)
    local player = getSpecificPlayer(0)
    if not player or not bandit then return 0 end
    if FJ.Dist(player:getX(), player:getY(), bandit:getX(), bandit:getY()) > 12 then return 0 end
    local pinv, binv = player:getInventory(), bandit:getInventory()
    local n = 0
    while n < (cnt or 1) do
        local item = FJ.FindInv(player, fullType) -- works on any inventory-bearing object
        if not item then break end
        pinv:Remove(item)
        binv:AddItem(item)
        n = n + 1
    end
    if n > 0 then
        pinv:setDrawDirty(true)
        binv:setDrawDirty(true)
    end
    return n
end

--- 分配工作時自動從玩家身上補工具
function FJ.Supply(bandit, job)
    local player = getSpecificPlayer(0)
    if not player then return end
    local given = {}
    local function give(fullType, cnt, label)
        local n = 0
        while n < (cnt or 1) do
            local pinv = player:getInventory()
            local item = FJ.FindInv(player, fullType)
            if not item then break end
            pinv:Remove(item)
            bandit:getInventory():AddItem(item)
            n = n + 1
        end
        if n > 0 then given[#given + 1] = (label or fullType) .. " x" .. n end
    end

    local auto = (job == "auto")
    if auto or job == "farm" then give("Base.WateredCan", 1, FJ.T("cq109")) end
    if auto or job == "clean" then give("Base.Broom", 1, FJ.T("cq110")); give("Base.Bleach", 1, FJ.T("cq111")) end
    if auto or job == "generator" then give("Base.PetrolCan", 1, FJ.T("cq112")); give("Base.ElectronicsScrap", 5, FJ.T("cq113")) end
    if auto or job == "chop" then
        local pinv = player:getInventory()
        local items = pinv:getItems()
        for i = 0, items:size() - 1 do
            local item = items:get(i)
            if item:hasTag(ItemTag.CHOP_TREE) then
                pinv:Remove(item)
                bandit:getInventory():AddItem(item)
                given[#given + 1] = item:getName() or FJ.T("cq114")
                break
            end
        end
    end

    if #given > 0 then
        player:getInventory():setDrawDirty(true)
        bandit:getInventory():setDrawDirty(true)
        FJ.Say(bandit, FJ.T("cq115") .. table.concat(given, ", "), 0.7, 1, 0.8)
    end
end

--- 從友軍身上把工具收回玩家揹包
function FJ.TakeTools(bandit)
    local player = getSpecificPlayer(0)
    if not player or not bandit then return end
    if FJ.Dist(player:getX(), player:getY(), bandit:getX(), bandit:getY()) > 12 then
        player:Say(FJ.T("cq116"), "UI")
        return
    end
    local types = { "Base.WateredCan", "Base.Broom", "Base.Bleach", "Base.PetrolCan", "Base.ElectronicsScrap" }
    local binv, pinv = bandit:getInventory(), player:getInventory()
    local n = 0
    for _, t in ipairs(types) do
        local item = FJ.FindInv(bandit, t)
        if item then
            binv:Remove(item)
            pinv:AddItem(item)
            n = n + 1
        end
    end
    if ItemTag and ItemTag.CHOP_TREE then
        local items = binv:getItems()
        for i = items:size() - 1, 0, -1 do
            local item = items:get(i)
            if item:hasTag(ItemTag.CHOP_TREE) then
                binv:Remove(item)
                pinv:AddItem(item)
                n = n + 1
            end
        end
    end
    pinv:setDrawDirty(true)
    binv:setDrawDirty(true)
    if n > 0 then player:Say(FJ.T("cq117") .. n .. FJ.T("cq118"), "UI") end
end

--- 設定工作區（當前玩家腳下）
function FJ.SetHome(bandit)
    local player = getSpecificPlayer(0)
    if not player or not bandit then return end
    local fj = FJ.Get(bandit)
    if not fj then return end
    fj.home = { x = math.floor(player:getX()), y = math.floor(player:getY()), z = player:getZ() }
    fj.mem = {}
    FJ.Say(bandit, FJ.T("cq119"), 0.7, 1, 0.8)
    FJ.Log("home set " .. fj.home.x .. "," .. fj.home.y .. "," .. fj.home.z)
end

--- 切換工作
function FJ.SetJob(bandit, job)
    local fj = FJ.Get(bandit)
    if not fj then return end
    if not FJ.jobNames[job] then return end

    if fj.job == job then
        FJ.Say(bandit, FJ.T("cq120") .. (FJ.JobName(job) or job) .. FJ.T("cq121"), 0.9, 0.9, 0.9)
        return
    end

    fj.job = job
    fj.mem = {}

    -- 分配新工作時，把工作區設到玩家腳下（明確的“在這裡幹活”指令）
    local player = getSpecificPlayer(0)
    if player and job ~= "follow" then
        fj.home = { x = math.floor(player:getX()), y = math.floor(player:getY()), z = player:getZ() }
    end

    if Bandit then
        if FJ.CancelWorkTask then FJ.CancelWorkTask(bandit) end
        Bandit.ClearTasks(bandit)
        Bandit.ForceStationary(bandit, false)
        Bandit.SetProgram(bandit, "Companion")
    end

    local brain = FJ.Brain(bandit)
    if brain then
        BanditBrain.Update(bandit, brain)
    end

    if job == "follow" then
        FJ.Say(bandit, FJ.T("cq122"), 0.7, 1, 0.8)
    else
        local hint = FJ.JobHint(job)
        FJ.Say(bandit, FJ.T("cq123") .. (FJ.JobName(job) or job) .. (hint and ("(" .. hint .. ")") or ""), 0.7, 1, 0.8)
        FJ.Supply(bandit, job)
    end
    FJ.Log("job of " .. tostring(brain and brain.fullname or "bandit") .. " -> " .. job)
end

--- 清理某格血跡/作物的冷卻記錄
function FJ.OnCooldown(fj, kind, key, seconds)
    if not fj then return false end
    fj.mem.cooldowns = fj.mem.cooldowns or {}
    local k = kind .. ":" .. key
    local untilT = fj.mem.cooldowns[k]
    return untilT ~= nil and untilT > FJ.Now()
end

function FJ.SetCooldown(fj, kind, key, seconds)
    if not fj then return end
    fj.mem.cooldowns = fj.mem.cooldowns or {}
    fj.mem.cooldowns[kind .. ":" .. key] = FJ.Now() + (seconds or 60) * 1000
end

--- 單個同伴的「上車跟隨」開關
function FJ.SetVehicleFollow(bandit, on)
    local fj = FJ.Get(bandit)
    if not fj then return nil end
    fj.noVehicle = not on
    FJ.Say(bandit, on and FJ.T("cq124") or FJ.T("cq125"), 0.7, 1, 0.8)
    return on
end

function FJ.IsVehicleFollow(bandit)
    local fj = FJ.Get(bandit)
    if not fj then return false end
    return not fj.noVehicle
end
