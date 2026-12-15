local CarryAnimation = {}

local carryRegistry = {}
local originalCarryContents = {}

local COPY_ATTRIBUTES = {
    "ID",
    "ContentParts",
}

local function copyAttributesFromTo(fromModule, toModule)
    local count = 0
    for _, attrName in ipairs(COPY_ATTRIBUTES) do
        local ok, value = pcall(function()
            return fromModule:GetAttribute(attrName)
        end)
        if ok and value ~= nil then
            pcall(function()
                toModule:SetAttribute(attrName, value)
            end)
            count = count + 1
        end
    end
    return count
end

function CarryAnimation.scan()
    carryRegistry = {}
    local found = false

    local roots = {
        game:GetService("ReplicatedStorage"):FindFirstChild("Items")
            and game:GetService("ReplicatedStorage").Items:FindFirstChild("ItemPacks"),
        game:GetService("ReplicatedStorage"):FindFirstChild("Items")
            and game:GetService("ReplicatedStorage").Items:FindFirstChild("BaseItems"),
    }

    local function collectModules(parent, pathPrefix)
        for _, child in ipairs(parent:GetChildren()) do
            if child:IsA("ModuleScript") then
                local key = child.Name
                if carryRegistry[key] then
                    local i = 2
                    while carryRegistry[key .. " (" .. i .. ")"] do
                        i = i + 1
                    end
                    key = key .. " (" .. i .. ")"
                end
                carryRegistry[key] = {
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
                if child.Name == "CarryAnimations" then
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
    for name, _ in pairs(carryRegistry) do
        table.insert(names, name)
    end
    table.sort(names)

    return names, found
end

local function saveOriginalCarry(name)
    if originalCarryContents[name] then return end
    local entry = carryRegistry[name]
    if not entry then return end

    local saved = {
        children = {},
        name = nil,
        desc = nil,
        creator = nil,
        header = nil,
        sound = nil,
        attributes = {},
    }

    for _, child in ipairs(entry.module:GetChildren()) do
        saved.children[child.Name] = child:Clone()
    end

    for _, attrName in ipairs(COPY_ATTRIBUTES) do
        local ok, value = pcall(function()
            return entry.module:GetAttribute(attrName)
        end)
        if ok and value ~= nil then
            saved.attributes[attrName] = value
        end
    end

    local ok, data = pcall(require, entry.module)
    if ok and type(data) == "table" then
        if data.AppearanceInfo then
            saved.name = data.AppearanceInfo.Name
            saved.desc = data.AppearanceInfo.Desc
            saved.creator = data.AppearanceInfo.Creator
        end
        if data.UIInfo then
            saved.header = data.UIInfo.Header
        end
        if data.CarryInfo then
            saved.sound = data.CarryInfo.Sound
        end
    end

    originalCarryContents[name] = saved
end

function CarryAnimation.replace(targetName, donorName)
    local targetEntry = carryRegistry[targetName]
    local donorEntry = carryRegistry[donorName]
    if not targetEntry or not donorEntry then
        return false, "CarryAnimation not found in registry"
    end

    saveOriginalCarry(targetName)

    local donorChildren = donorEntry.module:GetChildren()
    if #donorChildren == 0 then
        return false, "Donor has no children"
    end

    local removedCount = 0
    for _, child in ipairs(targetEntry.module:GetChildren()) do
        child:Destroy()
        removedCount = removedCount + 1
    end

    local addedCount = 0
    for _, child in ipairs(donorChildren) do
        local clone = child:Clone()
        clone.Parent = targetEntry.module
        addedCount = addedCount + 1
    end

    local attrCount = copyAttributesFromTo(donorEntry.module, targetEntry.module)

    local okTarget, targetData = pcall(require, targetEntry.module)
    local okDonor, donorData = pcall(require, donorEntry.module)

    if okTarget and okDonor and type(targetData) == "table" and type(donorData) == "table" then
        if donorData.AppearanceInfo then
            targetData.AppearanceInfo = targetData.AppearanceInfo or {}
            if donorData.AppearanceInfo.Name then
                targetData.AppearanceInfo.Name = donorData.AppearanceInfo.Name
            end
            if donorData.AppearanceInfo.Desc then
                targetData.AppearanceInfo.Desc = donorData.AppearanceInfo.Desc
            end
            if donorData.AppearanceInfo.Creator then
                targetData.AppearanceInfo.Creator = donorData.AppearanceInfo.Creator
            end
        end

        if donorData.UIInfo and donorData.UIInfo.Header then
            targetData.UIInfo = targetData.UIInfo or {}
            targetData.UIInfo.Header = donorData.UIInfo.Header
        end

        if donorData.CarryInfo and donorData.CarryInfo.Sound then
            targetData.CarryInfo = targetData.CarryInfo or {}
            targetData.CarryInfo.Sound = donorData.CarryInfo.Sound
        end
    end

    return true, string.format(
        "Removed %d, added %d objects, copied %d attributes from '%s' to '%s' (Name, Desc, Creator, Header, Sound, ID, ContentParts)",
        removedCount, addedCount, attrCount, donorName, targetName
    )
end

function CarryAnimation.restore(targetName)
    local saved = originalCarryContents[targetName]
    if not saved then
        return false, "Original not saved (replace was not performed)"
    end
    local entry = carryRegistry[targetName]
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

    local attrRestored = 0
    for _, attrName in ipairs(COPY_ATTRIBUTES) do
        if saved.attributes[attrName] ~= nil then
            pcall(function()
                entry.module:SetAttribute(attrName, saved.attributes[attrName])
            end)
            attrRestored = attrRestored + 1
        else
            pcall(function()
                entry.module:SetAttribute(attrName, nil)
            end)
        end
    end

    local ok, data = pcall(require, entry.module)
    if ok and type(data) == "table" then
        data.AppearanceInfo = data.AppearanceInfo or {}
        if saved.name ~= nil then data.AppearanceInfo.Name = saved.name end
        if saved.desc ~= nil then data.AppearanceInfo.Desc = saved.desc end
        if saved.creator ~= nil then data.AppearanceInfo.Creator = saved.creator end

        if saved.header ~= nil then
            data.UIInfo = data.UIInfo or {}
            data.UIInfo.Header = saved.header
        end

        if saved.sound ~= nil then
            data.CarryInfo = data.CarryInfo or {}
            data.CarryInfo.Sound = saved.sound
        end
    end

    return true, string.format("Restored %d objects, %d attributes for '%s'", restored, attrRestored, targetName)
end

return CarryAnimation
