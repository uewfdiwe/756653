local EmoteChanger = {}

local emoteRegistry = {}
local originalEmoteContents = {}

local function getRS()
    return game:GetService("ReplicatedStorage")
end

local function safeRequire(path)
    local ok, mod = pcall(function()
        return require(path)
    end)
    if ok and type(mod) == "table" then
        return mod
    end
    return nil
end

local function getModules()
    local RS = getRS()
    local Items = RS:FindFirstChild("Items")
    local Protocol = Items and safeRequire(Items:FindFirstChild("Protocol"))
    local Content = Items and safeRequire(Items:FindFirstChild("Content"))
    local Delivery = Items and safeRequire(Items:FindFirstChild("Delivery"))
    local Requests = Items and safeRequire(Items:FindFirstChild("Requests"))
    return Protocol, Content, Delivery, Requests
end

local function getItemContentFolder()
    local pg = game:GetService("Players").LocalPlayer:FindFirstChild("PlayerGui")
    if not pg then return nil end
    return pg:FindFirstChild("ItemContent")
end

local function getPartFolder(id)
    local ic = getItemContentFolder()
    if not ic then return nil end
    return ic:FindFirstChild(tostring(id))
end

local function getEmoteId(entry)
    if not entry or not entry.module then return nil end
    local attr = entry.module:GetAttribute("ID")
    if type(attr) == "number" then return attr end
    if type(attr) == "string" then
        local n = tonumber(attr)
        if n then return n end
    end
    return nil
end

local function getVisualPart(module, partName)
    local _, Content = getModules()
    if Content then
        local ok, part = pcall(function()
            return Content.Peek(module, partName)
        end)
        if ok and part then return part end
    end
    return module:FindFirstChild(partName)
end

local function forceDelivery(entry, partName)
    local Protocol, Content, Delivery, Requests = getModules()
    local id = getEmoteId(entry)
    if not id then return end

    if Requests then
        pcall(function()
            Requests.Forget(id)
        end)
    end

    if Delivery then
        pcall(function()
            Delivery.Request(id, Protocol and Protocol.FullRequest or 4)
        end)
    end
end

function EmoteChanger.scan()
    emoteRegistry = {}
    local found = false
    local RS = getRS()

    local roots = {
        RS:FindFirstChild("Items") and RS.Items:FindFirstChild("ItemPacks"),
        RS:FindFirstChild("Items") and RS.Items:FindFirstChild("BaseItems"),
    }

    local function collectModules(parent, pathPrefix)
        for _, child in ipairs(parent:GetChildren()) do
            if child:IsA("ModuleScript") then
                local key = child.Name
                if emoteRegistry[key] then
                    local i = 2
                    while emoteRegistry[key .. " (" .. i .. ")"] do
                        i = i + 1
                    end
                    key = key .. " (" .. i .. ")"
                end
                emoteRegistry[key] = {
                    module = child,
                    path = pathPrefix .. "." .. child.Name,
                    realName = child.Name,
                }
                found = true
            elseif child:IsA("Folder") then
                collectModules(child, pathPrefix .. "." .. child.Name)
            end
        end
    end

    local function walk(parent, pathPrefix, depth)
        if depth > 15 then return end
        for _, child in ipairs(parent:GetChildren()) do
            if child:IsA("Folder") then
                if child.Name == "Emotes" then
                    collectModules(child, pathPrefix .. "." .. child.Name)
                else
                    walk(child, pathPrefix .. "." .. child.Name, depth + 1)
                end
            end
        end
    end

    for _, root in ipairs(roots) do
        if root then
            pcall(function()
                walk(root, "ReplicatedStorage.Items." .. root.Name, 0)
            end)
        end
    end

    local names = {}
    for name, _ in pairs(emoteRegistry) do
        table.insert(names, name)
    end
    table.sort(names)

    return names, found
end

function EmoteChanger.getSelectionVariants(donorName)
    local entry = emoteRegistry[donorName]
    if not entry then return {} end

    local selection = getVisualPart(entry.module, "Selection")
    if not selection then return {} end

    local variants = {}
    for _, child in ipairs(selection:GetChildren()) do
        if child:IsA("Folder") then
            table.insert(variants, child.Name)
        end
    end
    table.sort(variants)
    return variants
end

local function saveOriginalEmote(name)
    if originalEmoteContents[name] then return end
    local entry = emoteRegistry[name]
    if not entry then return end

    local saved = {
        children = {},
        name = nil,
        desc = nil,
        creator = nil,
        icon = nil,
        speedMult = nil,
        sound = nil,
        header = nil,
        contentFolderChildren = nil,
    }

    for _, child in ipairs(entry.module:GetChildren()) do
        saved.children[child.Name] = child:Clone()
    end

    local id = getEmoteId(entry)
    if id then
        local folder = getPartFolder(id)
        if folder then
            saved.contentFolderChildren = {}
            for _, child in ipairs(folder:GetChildren()) do
                saved.contentFolderChildren[child.Name] = child:Clone()
            end
        end
    end

    local ok, data = pcall(require, entry.module)
    if ok and type(data) == "table" then
        if data.AppearanceInfo then
            saved.name = data.AppearanceInfo.Name
            saved.desc = data.AppearanceInfo.Desc
            saved.creator = data.AppearanceInfo.Creator
            saved.icon = data.AppearanceInfo.Icon
        end
        if data.EmoteInfo then
            saved.speedMult = data.EmoteInfo.SpeedMult
            saved.sound = data.EmoteInfo.Sound
        end
        if data.UIInfo then
            saved.header = data.UIInfo.Header
        end
    end

    originalEmoteContents[name] = saved
end

local function copyAllParts(targetFolder, donorFolder)
    if not targetFolder or not donorFolder then return 0 end

    local parts = {
        "Character",
        "CharacterClassic",
        "Viewmodel",
        "Headgear",
        "Classic",
        "Selection",
        "Visual",
        "Aura",
        "Variant",
        "VariantViewmodel",
    }

    local copied = 0
    for _, partName in ipairs(parts) do
        local donorPart = donorFolder:FindFirstChild(partName)
        local targetPart = targetFolder:FindFirstChild(partName)

        if targetPart then
            targetPart:Destroy()
        end

        if donorPart then
            local clone = donorPart:Clone()
            clone.Parent = targetFolder
            copied = copied + 1
        end
    end

    return copied
end

function EmoteChanger.replace(targetName, donorName, selectionVariant)
    local targetEntry = emoteRegistry[targetName]
    local donorEntry = emoteRegistry[donorName]
    if not targetEntry or not donorEntry then
        return false, "Emote not found in registry"
    end

    saveOriginalEmote(targetName)

    local okTarget, targetData = pcall(require, targetEntry.module)
    local okDonor, donorData = pcall(require, donorEntry.module)

    if not okTarget or not okDonor or type(targetData) ~= "table" or type(donorData) ~= "table" then
        return false, "Module data invalid"
    end

    local function copyField(section, field)
        if donorData[section] and donorData[section][field] ~= nil then
            targetData[section] = targetData[section] or {}
            targetData[section][field] = donorData[section][field]
        end
    end

    copyField("AppearanceInfo", "Name")
    copyField("AppearanceInfo", "Desc")
    copyField("AppearanceInfo", "Creator")
    copyField("AppearanceInfo", "Icon")
    copyField("EmoteInfo", "SpeedMult")
    copyField("EmoteInfo", "Sound")
    copyField("UIInfo", "Header")

    local removedCount = 0
    for _, child in ipairs(targetEntry.module:GetChildren()) do
        child:Destroy()
        removedCount = removedCount + 1
    end

    local sourceModule = donorEntry.module
    local selection = getVisualPart(donorEntry.module, "Selection")
    if selection and selectionVariant and selectionVariant ~= "" then
        local variantFolder = selection:FindFirstChild(selectionVariant)
        if variantFolder then
            sourceModule = variantFolder
        end
    end

    local addedCount = 0
    for _, child in ipairs(sourceModule:GetChildren()) do
        local clone = child:Clone()
        clone.Parent = targetEntry.module
        addedCount = addedCount + 1
    end

    local targetId = getEmoteId(targetEntry)
    local donorId = getEmoteId(donorEntry)
    local targetFolder = targetId and getPartFolder(targetId)
    local donorFolder = donorId and getPartFolder(donorId)

    local folderReplaced = 0
    if targetFolder and donorFolder then
        folderReplaced = copyAllParts(targetFolder, donorFolder)
    end

    forceDelivery(targetEntry, "Character")
    forceDelivery(targetEntry, "Viewmodel")
    forceDelivery(targetEntry, "Visual")
    forceDelivery(targetEntry, "Selection")

    local variantText = selectionVariant and (" [Variant: " .. selectionVariant .. "]") or ""
    return true, string.format(
        "Replaced module (%d/%d) and ItemContent parts (%d) from '%s'%s to '%s'",
        removedCount, addedCount, folderReplaced, donorName, variantText, targetName
    )
end

function EmoteChanger.restore(targetName)
    local saved = originalEmoteContents[targetName]
    if not saved then
        return false, "Original not saved"
    end
    local entry = emoteRegistry[targetName]
    if not entry then
        return false, "Module not found"
    end

    local id = getEmoteId(entry)
    if id and saved.contentFolderChildren then
        local folder = getPartFolder(id)
        if folder then
            for _, child in ipairs(folder:GetChildren()) do
                child:Destroy()
            end
            for _, clone in pairs(saved.contentFolderChildren) do
                local newClone = clone:Clone()
                newClone.Parent = folder
            end
        end
    end

    for _, child in ipairs(entry.module:GetChildren()) do
        child:Destroy()
    end

    local restored = 0
    for _, clone in pairs(saved.children or {}) do
        local newClone = clone:Clone()
        newClone.Parent = entry.module
        restored = restored + 1
    end

    local ok, data = pcall(require, entry.module)
    if ok and type(data) == "table" then
        data.AppearanceInfo = data.AppearanceInfo or {}
        if saved.name ~= nil then data.AppearanceInfo.Name = saved.name end
        if saved.desc ~= nil then data.AppearanceInfo.Desc = saved.desc end
        if saved.creator ~= nil then data.AppearanceInfo.Creator = saved.creator end
        if saved.icon ~= nil then data.AppearanceInfo.Icon = saved.icon end

        data.EmoteInfo = data.EmoteInfo or {}
        if saved.speedMult ~= nil then data.EmoteInfo.SpeedMult = saved.speedMult end
        if saved.sound ~= nil then data.EmoteInfo.Sound = saved.sound end

        data.UIInfo = data.UIInfo or {}
        if saved.header ~= nil then data.UIInfo.Header = saved.header end
    end

    forceDelivery(entry, "Character")
    forceDelivery(entry, "Viewmodel")

    return true, string.format("Restored %d module objects and ItemContent folder for '%s'", restored, targetName)
end

return EmoteChanger
