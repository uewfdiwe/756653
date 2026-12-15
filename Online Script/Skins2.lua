local Skins = {}

local skinRegistry = {}
local originalSkinContents = {}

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

function Skins.scan()
    skinRegistry = {}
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
                if skinRegistry[key] then
                    local i = 2
                    while skinRegistry[key .. " (" .. i .. ")"] do
                        i = i + 1
                    end
                    key = key .. " (" .. i .. ")"
                end
                skinRegistry[key] = {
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
                if child.Name == "Skins" then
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
    for name, _ in pairs(skinRegistry) do
        table.insert(names, name)
    end
    table.sort(names)

    return names, found
end

local function saveOriginalSkin(name)
    if originalSkinContents[name] then return end
    local entry = skinRegistry[name]
    if not entry then return end

    local saved = {
        children = {},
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

    originalSkinContents[name] = saved
end

function Skins.replace(targetName, donorName)
    local targetEntry = skinRegistry[targetName]
    local donorEntry = skinRegistry[donorName]
    if not targetEntry or not donorEntry then
        return false, "Skin not found in registry"
    end

    saveOriginalSkin(targetName)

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

    return true, string.format(
        "Removed %d, added %d objects, copied %d attributes from '%s' to '%s' (ID, ContentParts)",
        removedCount, addedCount, attrCount, donorName, targetName
    )
end

function Skins.restore(targetName)
    local saved = originalSkinContents[targetName]
    if not saved then
        return false, "Original not saved (replace was not performed)"
    end
    local entry = skinRegistry[targetName]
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

    return true, string.format("Restored %d objects, %d attributes for '%s'", restored, attrRestored, targetName)
end

return Skins
