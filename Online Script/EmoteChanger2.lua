local EmoteChanger = {}

local emoteRegistry = {}
local originalEmoteContents = {}

local function getContent()
    local RS = game:GetService("ReplicatedStorage")
    local ok, mod = pcall(function()
        return require(RS.Services.Items.Content)
    end)
    if ok and type(mod) == "table" then
        return mod
    end
    local ok2, mod2 = pcall(function()
        return require(RS.Items.Content)
    end)
    if ok2 and type(mod2) == "table" then
        return mod2
    end
    return nil
end

local function getVisualPart(module, partName)
    local Content = getContent()
    if Content then
        local ok, part = pcall(function()
            return Content.Peek(module, partName)
        end)
        if ok and part then
            return part
        end
        local ok2, cloned = pcall(function()
            return Content.Clone(module, partName)
        end)
        if ok2 and cloned then
            return cloned
        end
    end
    return module:FindFirstChild(partName)
end

function EmoteChanger.scan()
    emoteRegistry = {}
    local found = false

    local RS = game:GetService("ReplicatedStorage")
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
    }

    for _, child in ipairs(entry.module:GetChildren()) do
        saved.children[child.Name] = child:Clone()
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

function EmoteChanger.replace(targetName, donorName, selectionVariant)
    local targetEntry = emoteRegistry[targetName]
    local donorEntry = emoteRegistry[donorName]
    if not targetEntry or not donorEntry then
        return false, "Emote not found in registry"
    end

    saveOriginalEmote(targetName)

    local donorDataOk, donorData = pcall(require, donorEntry.module)
    local targetDataOk, targetData = pcall(require, targetEntry.module)

    if not donorDataOk or type(donorData) ~= "table" then
        return false, "Donor module data invalid"
    end
    if not targetDataOk or type(targetData) ~= "table" then
        return false, "Target module data invalid"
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

    local partsToCopy = {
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

    local donorSource = donorEntry.module

    if selectionVariant and selectionVariant ~= "" then
        local sel = getVisualPart(donorEntry.module, "Selection")
        if sel then
            local variantFolder = sel:FindFirstChild(selectionVariant)
            if variantFolder then
                donorSource = variantFolder
            end
        end
    end

    local removedCount = 0
    for _, child in ipairs(targetEntry.module:GetChildren()) do
        child:Destroy()
        removedCount = removedCount + 1
    end

    local addedCount = 0
    for _, partName in ipairs(partsToCopy) do
        local part = nil
        if donorSource ~= donorEntry.module then
            part = donorSource:FindFirstChild(partName)
        else
            part = getVisualPart(donorEntry.module, partName)
        end
        if part then
            local clone = part:Clone()
            clone.Parent = targetEntry.module
            addedCount = addedCount + 1
        end
    end

    local variantText = selectionVariant and (" [Variant: " .. selectionVariant .. "]") or ""
    return true, string.format(
        "Removed %d, added %d parts from '%s'%s to '%s' (Name, Desc, Creator, Icon, Header, Sound, SpeedMult)",
        removedCount, addedCount, donorName, variantText, targetName
    )
end

function EmoteChanger.restore(targetName)
    local saved = originalEmoteContents[targetName]
    if not saved then
        return false, "Original not saved (replace was not performed)"
    end
    local entry = emoteRegistry[targetName]
    if not entry then
        return false, "Module not found"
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

    return true, string.format("Restored %d objects + properties for '%s'", restored, targetName)
end

return EmoteChanger
