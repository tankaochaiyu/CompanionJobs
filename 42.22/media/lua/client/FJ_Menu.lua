--[[--------------------------------------------------------------------------
    Companion Jobs - 右鍵選單（client）
    友軍右鍵：招募 / 工作設定 / 給予物品與武器 / 上車跟隨。

    單人世界沿用本地邏輯；多人（服務端裝了本模組時）只發命令給伺服器，
    由服務端決定並驅動 NPC，客戶端只負責介面。
--------------------------------------------------------------------------]]

FJ = FJ or {}

local function isMP()
    return FJ.IsMultiplayer and FJ.IsMultiplayer()
end

local function player()
    return getPlayer and getPlayer() or getSpecificPlayer(0)
end

local function send(command, args)
    local p = player()
    if p then sendClientCommand(p, "CompanionJobs", command, args) end
end

local function banditAt(square)
    if not square then return nil end
    local zombie = square:getZombie()
    if not zombie then return nil end
    if not zombie:getVariableBoolean("Bandit") then return nil end
    if not FJ.IsFriendly(zombie) then return nil end
    return zombie
end

local function setJob(bandit, job)
    if isMP() then
        local p = player()
        send("SetJob", {
            id = FJ.IdOf(bandit),
            job = job,
            x = p and math.floor(p:getX()) or nil,
            y = p and math.floor(p:getY()) or nil,
            z = p and p:getZ() or nil,
        })
        return
    end
    FJ.SetJob(bandit, job)
end

local function recruit(bandit)
    if isMP() then
        send("Recruit", { id = FJ.IdOf(bandit) })
        return
    end
    FJ.Recruit(bandit)
end

local function dismiss(bandit)
    if isMP() then
        send("Dismiss", { id = FJ.IdOf(bandit) })
        return
    end
    FJ.Dismiss(bandit)
end

local function setHome(bandit)
    local p = player()
    if isMP() then
        send("SetHome", {
            id = FJ.IdOf(bandit),
            x = math.floor(p:getX()),
            y = math.floor(p:getY()),
            z = p:getZ(),
        })
        return
    end
    FJ.SetHome(bandit)
end

local function addJobMenu(context, playerNum, bandit)
    local fj = FJ.Get(bandit)
    local current = (fj and fj.job) or "follow"

    local option = context:addOption(FJ.T("cq012") .. (FJ.JobName(current) or FJ.T("cq013")) .. ")", playerNum)
    local sub = context:getNew(context)
    context:addSubMenu(option, sub)

    for _, job in ipairs(FJ.jobs) do
        local label = FJ.JobName(job) or job
        if job == current then label = label .. "  *" end
        sub:addOption(label, playerNum, function() setJob(bandit, job) end)
    end

    local hint = FJ.JobHint(current)
    if hint and current ~= "follow" then
        sub:addOption(FJ.T("cq014") .. hint, playerNum, function() end) -- 僅展示
    end

    sub:addOption(FJ.T("cq015"), playerNum, function() setHome(bandit) end)
    if not isMP() then
        sub:addOption(FJ.T("cq016"), playerNum, function() FJ.TakeTools(bandit) end)
    end

    if not isMP() then
        local vehOn = FJ.IsVehicleFollow(bandit)
        sub:addOption(FJ.T("cq017") .. (vehOn and FJ.T("cq018") or FJ.T("cq019")), playerNum, function()
            FJ.SetVehicleFollow(bandit, not FJ.IsVehicleFollow(bandit))
        end)
    end

    sub:addOption(FJ.T("cq020"), playerNum, function() dismiss(bandit) end)
end

local function giveItem(bandit, item)
    if isMP() then
        send("Give", { id = FJ.IdOf(bandit), itemType = item:getFullType() })
        return
    end
    local isWeapon = false
    pcall(function() isWeapon = item:IsWeapon() end)
    if isWeapon then
        FJ.GiveWeapon(bandit, item)
    else
        FJ.GiveItem(bandit, item)
    end
end

local function giveAmmo(bandit)
    if isMP() then
        send("GiveAmmo", { id = FJ.IdOf(bandit) })
        return
    end
    FJ.GiveAmmo(bandit)
end

local function addGiveMenu(context, playerNum, bandit)
    local p = player()
    if not p then return end
    local pinv = p:getInventory()
    if not pinv then return end

    local option = context:addOption(FJ.T("cq021"), playerNum)
    local sub = context:getNew(context)
    context:addSubMenu(option, sub)

    local weapons, others = {}, {}
    for _, item in ipairs(FJ.SnapshotItems(pinv)) do
        local isWeapon = false
        pcall(function() isWeapon = item:IsWeapon() end)
        if isWeapon then
            table.insert(weapons, item)
        else
            table.insert(others, item)
        end
    end

    local wopt = sub:addOption(FJ.T("cq022") .. #weapons .. ")", playerNum)
    local wsub = context:getNew(context)
    context:addSubMenu(wopt, wsub)
    if #weapons == 0 then
        wsub:addOption(FJ.T("cq023"), playerNum, function() end)
    end
    for i = 1, math.min(#weapons, 25) do
        local item = weapons[i]
        wsub:addOption(FJ.ItemName(item), playerNum, function() giveItem(bandit, item) end)
    end

    local oopt = sub:addOption(FJ.T("cq024") .. #others .. ")", playerNum)
    local osub = context:getNew(context)
    context:addSubMenu(oopt, osub)
    if #others == 0 then
        osub:addOption(FJ.T("cq025"), playerNum, function() end)
    end
    for i = 1, math.min(#others, 25) do
        local item = others[i]
        osub:addOption(FJ.ItemName(item), playerNum, function() giveItem(bandit, item) end)
    end

    sub:addOption(FJ.T("cq026"), playerNum, function() giveAmmo(bandit) end)
end

local function OnFillWorldObjectContextMenu(playerNum, context, worldobjects)
    if not (Bandit and BanditUtils and BanditBrain) then return end
    if not FJ._ctxSeen then
        FJ._ctxSeen = true
        FJ.Log(FJ.T("cq027"))
    end

    local square = BanditCompatibility.GetClickedSquare()
    local bandit = banditAt(square)
    if not bandit then return end

    if not FJ._menuSeen then
        FJ._menuSeen = true
        local name = "?"
        pcall(function() name = bandit:getVariableString("BanditName") or "?" end)
        FJ.Log(FJ.T("cq028") .. tostring(name))
    end

    if FJ.IsCompanion(bandit) then
        addJobMenu(context, playerNum, bandit)
    else
        context:addOption(FJ.T("cq029"), playerNum, function() recruit(bandit) end)
    end
    context:addOption(FJ.T("cq030"), playerNum, function() FJ.Status.Request(player(), bandit) end)
    addGiveMenu(context, playerNum, bandit)
end

Events.OnPreFillWorldObjectContextMenu.Add(OnFillWorldObjectContextMenu)

FJ.Log(FJ.T("cq031"))
