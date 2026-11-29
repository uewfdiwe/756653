local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local LocalPlayer = Players.LocalPlayer
local CharacterService = require(game:GetService("ReplicatedStorage").Services.Asset.CharacterService)

local UPDATE_INTERVAL = 0.2
local DOWNED_DURATION = 60

local espInstances = {}
local downedTimers = {}
local frozenTimers = {}
local updateConnection = nil
local accumulator = 0

_G.ExternalESPRunning = true

local function clearAll()
    for player, gui in pairs(espInstances) do
        if gui and gui.Parent then
            gui:Destroy()
        end
        espInstances[player] = nil
    end
    downedTimers = {}
    frozenTimers = {}
end

local function getPlayersFolder()
    return workspace:FindFirstChild("Players")
end

local function resolveModel(player)
    local folder = getPlayersFolder()
    if folder and player then
        local model = folder:FindFirstChild(player.Name)
        if model and model:IsA("Model") and model:GetAttribute("Team") ~= "Nextbot" then
            return model
        end
    end
    return player and player.Character or nil
end

local function resolveLocalRoot()
    local folder = getPlayersFolder()
    if folder then
        local model = folder:FindFirstChild(LocalPlayer.Name)
        local root = model and model:FindFirstChild("HumanoidRootPart")
        if root then
            return root
        end
    end
    local character = LocalPlayer.Character
    return character and character:FindFirstChild("HumanoidRootPart") or nil
end

local function resolveTargetPart(character)
    if not character then return nil end
    return character:FindFirstChild("Head")
        or character:FindFirstChild("UpperTorso")
        or character:FindFirstChild("HumanoidRootPart")
        or character.PrimaryPart
        or character:FindFirstChildWhichIsA("BasePart")
end

local function formatTime(seconds)
    seconds = math.max(0, math.floor(seconds))
    return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local function getPlayerState(player)
    local char
    if player == LocalPlayer then
        char = CharacterService:GetLocalCharacter()
    else
        char = CharacterService:GetCharacterFromPlayer(player)
    end
    return char and char.State and char.State.State or nil
end

local function isReviveState(state)
    return state == "Downed" or state == "Ragdolling"
end

local function hideDefaultName(character)
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if humanoid and humanoid.DisplayDistanceType ~= Enum.HumanoidDisplayDistanceType.None then
        humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
    end
end

local function createPlayerESP(player)
    if player == LocalPlayer then return end
    local character = resolveModel(player)
    if not character then return end
    local targetPart = resolveTargetPart(character)
    if not targetPart then return end

    hideDefaultName(character)

    local old = espInstances[player]
    if old and old.Parent then
        old:Destroy()
    end

    local billboard = Instance.new("BillboardGui")
    billboard.Name = "ExternalPlayerESP"
    billboard.Adornee = targetPart
    billboard.Size = UDim2.new(0, 180, 0, 40)
    billboard.StudsOffset = Vector3.new(0, 3.5, 0)
    billboard.AlwaysOnTop = true
    billboard.MaxDistance = 1500
    billboard.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    billboard.Parent = targetPart

    local label = Instance.new("TextLabel")
    label.Name = "ESPText"
    label.Size = UDim2.new(1, 0, 1, 0)
    label.BackgroundTransparency = 1
    label.Text = player.Name
    label.TextColor3 = Color3.fromRGB(255, 255, 255)
    label.TextSize = 14
    label.Font = Enum.Font.RobotoMono
    label.TextStrokeTransparency = 0.5
    label.TextStrokeColor3 = Color3.new(0, 0, 0)
    label.RichText = true
    label.Parent = billboard

    espInstances[player] = billboard
    return billboard
end

local function updateAll()
    if not _G.ExternalESPRunning then return end

    local myRoot = resolveLocalRoot()
    local now = workspace:GetServerTimeNow()

    for player, gui in pairs(espInstances) do
        local character = player and player.Parent and resolveModel(player) or nil
        if not player or not player.Parent or not character or not gui or not gui.Parent then
            if gui then gui:Destroy() end
            espInstances[player] = nil
            downedTimers[player] = nil
            frozenTimers[player] = nil
        else
            local targetPart = resolveTargetPart(character)
            local label = gui:FindFirstChild("ESPText")
            local state = getPlayerState(player)
            
            -- Если игрока взяли, GetCharacterFromPlayer вернет nil (state = nil).
            -- В таком случае, если таймер уже тикал, мы не сбрасываем его.
            local carried = (state == "Carried") or (state == nil and downedTimers[player] ~= nil)
            local isRevive = isReviveState(state) or character:FindFirstChild("Downed") ~= nil or carried

            hideDefaultName(character)

            if targetPart and gui.Adornee ~= targetPart then
                gui.Adornee = targetPart
                if gui.Parent ~= targetPart then
                    gui.Parent = targetPart
                end
            end

            if targetPart and label then
                local color = Color3.fromRGB(255, 255, 255)
                local suffix = ""
                local metersText = "?m"

                if isRevive then
                    if not downedTimers[player] then
                        downedTimers[player] = now
                    end

                    if carried then
                        if not frozenTimers[player] then
                            frozenTimers[player] = now - downedTimers[player]
                        end
                    else
                        if frozenTimers[player] then
                            downedTimers[player] = now - frozenTimers[player]
                            frozenTimers[player] = nil
                        end
                    end

                    local elapsed = if frozenTimers[player] then frozenTimers[player] else (now - downedTimers[player])
                    local timeLeft = math.max(0, DOWNED_DURATION - elapsed)
                    
                    color = Color3.fromRGB(255, 255, 0)
                    
                    suffix = string.format(" [<font color=\"#FF0000\">%s</font> <font color=\"#FFFF00\">Revives</font>]", formatTime(timeLeft))
                else
                    downedTimers[player] = nil
                    frozenTimers[player] = nil
                end

                if myRoot then
                    local distance = math.floor((targetPart.Position - myRoot.Position).Magnitude)
                    metersText = string.format("%dm", distance)
                end

                local newText = string.format("%s - [%s]%s", player.Name, metersText, suffix)
                if label.Text ~= newText then
                    label.Text = newText
                end
                if label.TextColor3 ~= color then
                    label.TextColor3 = color
                end
            end
        end
    end

    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and resolveModel(player) and not espInstances[player] then
            createPlayerESP(player)
        end
    end
end

local function start()
    _G.ExternalESPRunning = true
    if updateConnection then return true end

    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and resolveModel(player) then
            createPlayerESP(player)
        end
    end

    accumulator = 0
    updateConnection = RunService.Heartbeat:Connect(function(dt)
        accumulator = accumulator + (dt or 0)
        if accumulator >= UPDATE_INTERVAL then
            accumulator = 0
            pcall(updateAll)
        end
    end)
    pcall(updateAll)
    return true
end

local function stop()
    _G.ExternalESPRunning = false
    if updateConnection then
        updateConnection:Disconnect()
        updateConnection = nil
    end
    clearAll()
end

_G.StopExternalESP = stop

Players.PlayerRemoving:Connect(function(player)
    if espInstances[player] then
        espInstances[player]:Destroy()
        espInstances[player] = nil
    end
    downedTimers[player] = nil
    frozenTimers[player] = nil
end)

Players.PlayerAdded:Connect(function(player)
    if player == LocalPlayer then return end
    player.CharacterAdded:Connect(function()
        task.wait(0.5)
        if _G.ExternalESPRunning then
            createPlayerESP(player)
        end
    end)
end)

LocalPlayer.CharacterAdded:Connect(function()
    task.wait(0.8)
    if _G.ExternalESPRunning then
        updateAll()
    end
end)

return {
    Start = start,
    Stop = stop,
    ClearAll = clearAll,
    IsRunning = function()
        return _G.ExternalESPRunning == true
    end
}
