local PortalSpam = {}

local Players = game:GetService("Players")
local CharacterTask = game:GetService("ReplicatedStorage").Remotes.Character.CharacterTask
local LocalPlayer = Players.LocalPlayer

local running = false
local interval = 0.1
local OFFSET_Y = -3
local targetPlayer = nil
local loopThread = nil
local useSignal = false
local autoRandomTag = false

local function getTagFromModel(model)
    if not model then return nil end
    return model:GetAttribute("Tag")
end

local function getMyModel()
    local playersFolder = workspace:FindFirstChild("Players")
    if not playersFolder then return nil end
    return playersFolder:FindFirstChild(LocalPlayer.Name)
end

local function getRandomAlivePlayer()
    local playersFolder = workspace:FindFirstChild("Players")
    if not playersFolder then return nil end

    local alive = {}
    for _, model in ipairs(playersFolder:GetChildren()) do
        if model:IsA("Model") then
            local tag = model:GetAttribute("Tag")
            local humanoid = model:FindFirstChildOfClass("Humanoid")
            if tag and humanoid and humanoid.Health > 0 then
                table.insert(alive, {
                    tag = tag,
                    model = model,
                    player = Players:FindFirstChild(model.Name)
                })
            end
        end
    end

    if #alive == 0 then return nil end
    return alive[math.random(1, #alive)]
end

local function getTarget()
    if autoRandomTag then
        return getRandomAlivePlayer()
    end

    if targetPlayer and targetPlayer.Character then
        local hrp = targetPlayer.Character:FindFirstChild("HumanoidRootPart")
        if hrp then
            return {
                tag = targetPlayer.Character:GetAttribute("Tag"),
                model = targetPlayer.Character,
                player = targetPlayer
            }
        end
    end

    return nil
end

local function firePortal(tag, color, pos)
    if useSignal then
        pcall(function()
            firesignal(CharacterTask.OnClientEvent,
                tag,
                "PortalTeleport",
                {
                    Color = color,
                    To = pos,
                    From = pos
                }
            )
        end)
    else
        pcall(function()
            CharacterTask:FireServer("PortalTeleport", {
                Color = color,
                To = pos,
                From = pos
            })
        end)
    end
end

local function loop()
    while running do
        local target = getTarget()

        if target and target.model then
            local hrp = target.model:FindFirstChild("HumanoidRootPart")
            if hrp then
                local pos = hrp.Position + Vector3.new(0, OFFSET_Y, 0)
                firePortal(target.tag, "Blue", pos)
                firePortal(target.tag, "Yellow", pos)
            end
        end

        task.wait(interval)
    end
    loopThread = nil
end

function PortalSpam.start()
    if running then return end
    running = true

    if loopThread then
        task.cancel(loopThread)
        loopThread = nil
    end

    loopThread = task.spawn(loop)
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
    autoRandomTag = false
end

function PortalSpam.setAutoRandom(enabled)
    autoRandomTag = enabled
    if enabled then
        targetPlayer = nil
    end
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

function PortalSpam.setUseSignal(v)
    useSignal = v and true or false
end

function PortalSpam.isRunning()
    return running
end

function PortalSpam.isUsingSignal()
    return useSignal
end

function PortalSpam.isAutoRandom()
    return autoRandomTag
end

return PortalSpam
