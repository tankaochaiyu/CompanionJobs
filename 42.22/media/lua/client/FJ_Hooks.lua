--[[--------------------------------------------------------------------------
    Companion Jobs - 程式掛鉤（client）
    攔截 ZombiePrograms.Companion.Main / CompanionGuard.Main：
    有工作任務時由本模組接管計劃，否則回退到 Bandits 原本的跟隨/守衛邏輯。
--------------------------------------------------------------------------]]

FJ = FJ or {}

--- 記錄“幹活進度”，每完成 3 次動作讓該工作休息 90 秒（避免一直只砍樹）
function FJ.NoteProgress(bandit, fj, tasks)
    if fj.job == "guard" then return end
    local actionable = false
    for _, t in ipairs(tasks) do
        if t.action ~= "Move" and t.action ~= "GoTo" then
            actionable = true
            break
        end
    end
    if not actionable then return end

    local jobKey = fj.job
    if jobKey == "auto" then jobKey = fj.mem.autoJob or "auto" end

    if type(fj.mem.count) ~= "table" then fj.mem.count = {} end
    fj.mem.count[jobKey] = (fj.mem.count[jobKey] or 0) + 1
    if fj.mem.count[jobKey] >= 3 then
        fj.mem.count[jobKey] = 0
        FJ.SetCooldown(fj, "jobcd", jobKey, 90)
        FJ.Log("job '" .. tostring(jobKey) .. "' rests for 90s")
    end
end

--- 由 Bandits 的 GenerateTask 呼叫（任務佇列為空時）
function FJ.Plan(bandit)
    if not FJ.IsCompanion(bandit) then return nil end
    if Bandit.HasTask(bandit) then return nil end

    local fj = FJ.Get(bandit)
    if not fj then return nil end

    -- 「跟隨我」的同伴：玩家在車裡就上車，下車就跟著下車
    if not FJ.IsMultiplayer() and FJ.VehicleFollow and FJ.Vehicle and (not fj.job or fj.job == "follow") then
        local vplan = FJ.Vehicle.Plan(bandit, fj)
        if vplan then return vplan end
    end

    if not fj.job or fj.job == "follow" then
        if FJ.SeatGuard then return FJ.SeatGuard.PlanFollow(bandit) end
        return nil
    end

    local data = FJ.Scan.Get(bandit)
    if not data then
        return { status = true, next = "Main", tasks = { FJ.IdleTask(bandit) } }
    end

    local tasks = {}
    local ok, err = pcall(FJ.Jobs.Run, bandit, fj, data, tasks)
    if not ok then
        local now = FJ.Now()
        if not fj.mem.jobErrorAt or now - fj.mem.jobErrorAt >= 60000 then
            fj.mem.jobErrorAt = now
            FJ.Log("jobs run error: " .. tostring(err))
        end
        return { status = true, next = "Main", tasks = { FJ.IdleTask(bandit) } }
    end

    if #tasks == 0 then
        if fj.job == "auto" then
            if FJ.SeatGuard then return FJ.SeatGuard.PlanFollow(bandit) end
            return nil
        end
        tasks[1] = FJ.IdleTask(bandit)
    else
        FJ.NoteProgress(bandit, fj, tasks)
    end

    if fj.job ~= "guard" then
        Bandit.ForceStationary(bandit, false)
    end

    return { status = true, next = "Main", tasks = tasks }
end

--- 原版 Companion.Main 在找不到主人（master）時，會每個 tick 塞一個
--- {action="Time", anim="Shrug"}：NPC 就會原地反覆舉手放下。
--- 這裡把它換成普通的待命動作，不再重複播放 Shrug。
local function onlyShrug(plan)
    if type(plan) ~= "table" or type(plan.tasks) ~= "table" or #plan.tasks == 0 then
        return false
    end
    for _, t in ipairs(plan.tasks) do
        if type(t) ~= "table" or t.action ~= "Time" or t.anim ~= "Shrug" then
            return false
        end
    end
    return true
end

local function installPrograms()
    if not ZombiePrograms then return false end
    local wrapped = false
    local targets = { ZombiePrograms.Companion, ZombiePrograms.CompanionGuard }
    for _, prog in ipairs(targets) do
        if prog and not prog.__fjWrapped and type(prog.Main) == "function" then
            prog.__fjWrapped = true
            local orig = prog.Main
            prog.Main = function(bandit)
                local ok, plan = pcall(FJ.Plan, bandit)
                if ok and plan then return plan end
                if not ok then FJ.Log("plan error: " .. tostring(plan)) end
                local res = orig(bandit)
                if onlyShrug(res) then
                    if not FJ._shrugWarned then
                        FJ._shrugWarned = true
                        FJ.Log("companion without master: using idle instead of Shrug loop")
                    end
                    return { status = true, next = "Main", tasks = { FJ.IdleTask(bandit) } }
                end
                return res
            end
            wrapped = true
        end
    end
    return wrapped
end

local function Install()
    FJ.Scan.Clear()
    if not Bandit or not ZombiePrograms then
        FJ.Log(FJ.T("cq010"))
        return
    end
    local ok = installPrograms()
    FJ.Log("v" .. FJ.version .. FJ.T("cq011") .. tostring(ok) .. ")")
end

Events.OnGameStart.Add(function() Install() end)
Install()
