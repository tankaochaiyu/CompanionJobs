--[[--------------------------------------------------------------------------
    Companion Jobs - client networking

    On a dedicated server the work decisions are made by
    media/lua/server/FJ_ServerJobs.lua. The server sends "Hello" so the client
    knows it may stop planning locally, and "Notify" for user feedback.
--------------------------------------------------------------------------]]

FJ = FJ or {}

local function OnServerCommand(module, command, args)
    if module ~= "CompanionJobs" then return end

    if command == "Hello" then
        if not FJ.serverAlive then
            FJ.serverAlive = true
            FJ.Log(FJ.T("cq032"))
        end
        return
    end

    if command == "Notify" then
        local player = getPlayer()
        if player and args and args.text then
            player:Say(tostring(args.text), "UI")
        end
        return
    end

    if command == "StatusData" and args then
        if FJ.Status and FJ.Status.Show then
            FJ.Status.Show(args)
        end
        return
    end
end

Events.OnServerCommand.Add(OnServerCommand)
