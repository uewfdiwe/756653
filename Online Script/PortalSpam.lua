local PortalSpam = {}

local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local CharacterTask = game:GetService("ReplicatedStorage").Remotes.Character.CharacterTask

local LocalPlayer = Players.LocalPlayer

local running = false
local interval = 0.1
local OFFSET_Y = -3
local targetPlayer = nil
local loopThread = nil

local function getTargetPosition()
    if targetPlayer and targetPlayer.Character then
        local hrp = targetPlayer.Character:FindFirstChild("HumanoidRootPart")
        if hrp then
            return hrp.Position + Vector3.new(0, OFFSET_Y, 0)
        end
    end
    return nil
end

function PortalSpam.start()
    if running then return end
    running = true

    if loopThread then
        task.cancel(loopThread)
        loopThread = nil
    end

    loopThread = task.spawn(function()
        while running do
            local pos = getTargetPosition()
            if pos then
                pcall(function()
                    CharacterTask:FireServer("PortalTeleport", {
                        Color = "Blue",
                        To = pos,
                        From = pos
                    })
                end)

                pcall(function()
                    CharacterTask:FireServer("PortalTeleport", {
                        Color = "Yellow",
                        To = pos,
                        From = pos
                    })
                end)
            end
            task.wait(interval)
        end
        loopThread = nil
    end)
end

function PortalSpam.stop()
    running = false
    if loopThread then
        task.cancel(loopThread)
        loopThread = nil
    end
end

function PortalSpam.setTarget(player)
    targetPlayer = player
end

function PortalSpam.getPlayers()
    local list = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        table.insert(list, plr.Name)
    end
    return list
end

function PortalSpam.setInterval(v)
    interval = tonumber(v) or 0.1
end

function PortalSpam.setOffsetY(v)
    OFFSET_Y = tonumber(v) or -3
end

function PortalSpam.isRunning()
    return running
end

return PortalSpam
