local Defibrillator = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CharacterService = require(ReplicatedStorage.Services.Asset.CharacterService)

local running = false
local thread = nil
local onlyNearby = false
local toolName = "Defibrillator"
local interval = 0.5
local reviveRadius = 10

local function toBuffer(bytes)
    local b = buffer.create(#bytes)
    for i = 1, #bytes do
        buffer.writeu8(b, i - 1, bytes[i])
    end
    return b
end

local bufferData = toBuffer({ 1, 1, 1, 1 })

local function getLocalHRP()
    local char = Players.LocalPlayer.Character
    if char then
        return char:FindFirstChild("HumanoidRootPart")
    end
    return nil
end

local function isNearby(targetModel)
    local myHRP = getLocalHRP()
    if not myHRP or not targetModel then return false end
    local targetHRP = targetModel:FindFirstChild("HumanoidRootPart")
    if not targetHRP then return false end
    return (myHRP.Position - targetHRP.Position).Magnitude <= reviveRadius
end

local function equip()
    local char = CharacterService:GetLocalCharacter()
    if not char then return end

    if char.ToolProfile then
        pcall(function()
            local index = char.ToolProfile:EquipKeyToIndex(toolName)
            if index then
                char.ToolProfile:Equip(index)
            end
        end)
    end

    pcall(function()
        ReplicatedStorage.Remotes.Character.ToolAction:FireServer("Equip", toolName)
    end)
end

local function loop()
    while running do
        task.wait(interval)
        equip()

        local playersFolder = workspace:FindFirstChild("Players")
        if not playersFolder then
            continue
        end

        for _, model in ipairs(playersFolder:GetChildren()) do
            if model:IsA("Model") then
                local tag = model:GetAttribute("Tag")
                local team = model:GetAttribute("Team")

                if tag and team == "PlayerTeam" then
                    local char = CharacterService:GetCharacterFromTag(tag)
                    if char and char.State and char.State.State == "Downed" then
                        if not onlyNearby or isNearby(model) then
                            pcall(function()
                                ReplicatedStorage.Remotes.Character.ToolAction:FireServer(bufferData, tag)
                            end)
                        end
                    end
                end
            end
        end
    end
    thread = nil
end

function Defibrillator.start()
    if running then return end
    running = true
    thread = task.spawn(loop)
end

function Defibrillator.stop()
    running = false
    if thread then
        task.cancel(thread)
        thread = nil
    end
end

function Defibrillator.setOnlyNearby(v)
    onlyNearby = v and true or false
end

function Defibrillator.setToolName(v)
    if v and v ~= "" then
        toolName = v
    end
end

function Defibrillator.setInterval(v)
    local num = tonumber(v)
    if num and num > 0 then
        interval = num
    end
end

function Defibrillator.setRadius(v)
    local num = tonumber(v)
    if num and num > 0 then
        reviveRadius = num
    end
end

function Defibrillator.isRunning()
    return running
end

return Defibrillator
