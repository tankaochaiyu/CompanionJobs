--[[
    Companion Jobs - "injuries and current state" panel.

    Right clicking a companion opens this panel. Multiplayer asks the server for
    the numbers (the server brain owns the action queue), single player builds
    the same table locally.
]]

FJ = FJ or {}
FJ.Status = FJ.Status or {}

FJ.Status.PART_NAMES = {
    Head = FJ.T("cq034"), Neck = FJ.T("cq035"),
    Torso_Upper = FJ.T("cq036"), Torso_Lower = FJ.T("cq037"), Groin = FJ.T("cq038"),
    UpperArm_L = FJ.T("cq039"), UpperArm_R = FJ.T("cq040"),
    ForeArm_L = FJ.T("cq041"), ForeArm_R = FJ.T("cq042"),
    Hand_L = FJ.T("cq043"), Hand_R = FJ.T("cq044"),
    Thigh_L = FJ.T("cq045"), Thigh_R = FJ.T("cq046"),
    Shin_L = FJ.T("cq047"), Shin_R = FJ.T("cq048"),
    Foot_L = FJ.T("cq049"), Foot_R = FJ.T("cq050"),
}

local function partName(name)
    return FJ.Status.PART_NAMES[name] or tostring(name)
end

local function jobName(key)
    if FJ.JobName then local n = FJ.JobName(key); if n then return n end end
    return tostring(key or "?")
end

local ACTION_NAMES = {
    follow = FJ.T("cq051"), patrol = FJ.T("cq052"), guard = FJ.T("cq053"),
    chop = FJ.T("cq054"), water = FJ.T("cq055"), fertilize = FJ.T("cq056"), fish = FJ.T("cq057"),
    forage = FJ.T("cq058"), clean = FJ.T("cq059"), gen = FJ.T("cq060"),
    loot = FJ.T("cq061"), store = FJ.T("cq062"), fill = FJ.T("cq063"),
    fire = FJ.T("cq064"), getfert = FJ.T("cq065"), idle = FJ.T("cq066"),
}

local function actionName(key)
    return ACTION_NAMES[key] or tostring(key or "idle")
end

-- single player: read the NPC directly
function FJ.Status.BuildLocal(bandit)
    local brain = FJ.Brain and FJ.Brain(bandit) or nil
    local fj = brain and brain.fj or {}
    local data = {
        name = tostring(brain and brain.fullname or FJ.T("cq067")),
        job = tostring(fj.job or "follow"),
        action = "idle",
        home = fj.home and (tostring(fj.home.x) .. "," .. tostring(fj.home.y)) or "?",
        health = 1.0,
        endurance = 1.0,
        fatigue = 0.0,
        parts = {},
        weapons = {},
    }
    pcall(function() data.health = tonumber(bandit:getHealth()) or 1.0 end)
    pcall(function() data.endurance = tonumber(bandit:getStats():get(CharacterStat.ENDURANCE)) or 1.0 end)
    pcall(function() data.fatigue = tonumber(bandit:getStats():get(CharacterStat.FATIGUE)) or 0.0 end)
    local ok, parts = pcall(function() return bandit:getBodyDamage():getBodyParts() end)
    if ok and parts then
        for i = 0, parts:size() - 1 do
            local part = parts:get(i)
            local entry = { type = "?", health = 100, bandage = false, bleed = false }
            pcall(function() entry.type = tostring(part:getType()) end)
            pcall(function() entry.health = tonumber(part:getHealth()) or 100 end)
            pcall(function() entry.bandage = part:isBandaged() and true or false end)
            pcall(function() entry.bleed = part:bleeding() and true or false end)
            data.parts[#data.parts + 1] = entry
        end
    end
    local w = brain and brain.weapons or {}
    if w.primary and w.primary.name then
        data.weapons[#data.weapons + 1] = w.primary.name .. " (" .. tostring(w.primary.bulletsLeft or 0) .. ")"
    end
    if w.secondary and w.secondary.name then
        data.weapons[#data.weapons + 1] = w.secondary.name .. " (" .. tostring(w.secondary.bulletsLeft or 0) .. ")"
    end
    if w.melee then data.weapons[#data.weapons + 1] = tostring(w.melee) end
    local tasks = brain and brain.tasks or {}
    if tasks and #tasks > 0 then data.action = tostring(tasks[1].action or "idle") end
    return data
end

function FJ.Status.Request(player, bandit)
    if FJ.IsMultiplayer and FJ.IsMultiplayer() then
        sendClientCommand(player, "CompanionJobs", "Status", { id = FJ.IdOf(bandit) })
    else
        FJ.Status.Show(FJ.Status.BuildLocal(bandit))
    end
end

--[[ panel ]]--

FJ.Status.Panel = ISPanel:derive("CompanionStatusPanel")

function FJ.Status.Panel:new(x, y, w, h, data)
    local o = ISPanel:new(x, y, w, h)
    setmetatable(o, self)
    self.__index = self
    o.data = data
    o.backgroundColor = { r = 0, g = 0, b = 0, a = 0.92 }
    o.borderColor = { r = 0.45, g = 0.45, b = 0.45, a = 1 }
    o.moveWithMouse = true
    return o
end

function FJ.Status.Panel:createChildren()
    ISPanel.createChildren(self)
    self.close = ISButton:new(self.width - 92, self.height - 34, 80, 24, getText("UI_Close") or "Close", self, self.onClose)
    self.close:initialise()
    self.close:instantiate()
    self:addChild(self.close)
end

function FJ.Status.Panel:onClose()
    self:setVisible(false)
    self:removeFromUIManager()
end

function FJ.Status.Panel:prerender()
    ISPanel.prerender(self)
    local d = self.data
    local y = 12
    local x = 14
    local lineH = 18

    self:drawText(d.name or FJ.T("cq067"), x, y, 1, 0.92, 0.72, 1, UIFont.Medium)
    y = y + 26
    self:drawText(FJ.T("cq068") .. jobName(d.job), x, y, 0.9, 0.9, 0.9, 1, UIFont.Small)
    y = y + lineH
    local act = FJ.T("cq069") .. actionName(d.action)
    if d.tx and d.ty then act = act .. "  (" .. tostring(d.tx) .. ", " .. tostring(d.ty) .. ")" end
    self:drawText(act, x, y, 0.9, 0.9, 0.9, 1, UIFont.Small)
    y = y + lineH
    self:drawText(FJ.T("cq070") .. tostring(d.home), x, y, 0.75, 0.75, 0.75, 1, UIFont.Small)
    y = y + lineH + 4

    local hp = math.floor((tonumber(d.health) or 0) * 100 + 0.5)
    local endur = math.floor((tonumber(d.endurance) or 0) * 100 + 0.5)
    local fatigue = math.floor((tonumber(d.fatigue) or 0) * 100 + 0.5)
    self:drawText(FJ.T("cq071") .. hp .. FJ.T("cq072") .. endur .. FJ.T("cq073") .. fatigue .. "%", x, y, 0.9, 0.9, 0.9, 1, UIFont.Small)
    y = y + lineH

    local weapons = ""
    if d.weapons and #d.weapons > 0 then weapons = table.concat(d.weapons, " / ") end
    self:drawText(FJ.T("cq074") .. (weapons ~= "" and weapons or FJ.T("cq075")), x, y, 0.9, 0.9, 0.9, 1, UIFont.Small)
    y = y + lineH + 4

    self:drawText(FJ.T("cq076"), x, y, 1, 0.8, 0.5, 1, UIFont.Small)
    y = y + lineH
    local hurt = 0
    for _, part in ipairs(d.parts or {}) do
        local h = tonumber(part.health) or 100
        if h < 100 or part.bandage or part.bleed then
            hurt = hurt + 1
            if y < self.height - 46 then
                local text = partName(part.type) .. "  " .. math.floor(h + 0.5) .. "%"
                if part.bleed then text = text .. FJ.T("cq077") end
                if part.bandage then text = text .. FJ.T("cq078") end
                local r, g, b = 0.85, 0.85, 0.85
                if part.bleed then r, g, b = 0.95, 0.45, 0.45
                elseif h < 50 then r, g, b = 0.95, 0.7, 0.4 end
                self:drawText(text, x + 10, y, r, g, b, 1, UIFont.Small)
                y = y + lineH
            end
        end
    end
    if hurt == 0 then
        self:drawText(FJ.T("cq079"), x + 10, y, 0.6, 0.9, 0.6, 1, UIFont.Small)
    end
end

function FJ.Status.Show(data)
    if not data then return end
    if FJ.Status.panel then
        FJ.Status.panel:setVisible(false)
        FJ.Status.panel:removeFromUIManager()
        FJ.Status.panel = nil
    end
    local w, h = 420, 400
    local screenW = getCore():getScreenWidth()
    local screenH = getCore():getScreenHeight()
    local panel = FJ.Status.Panel:new((screenW - w) / 2, (screenH - h) / 2, w, h, data)
    panel:initialise()
    panel:addToUIManager()
    panel:setAlwaysOnTop(true)
    FJ.Status.panel = panel
end
