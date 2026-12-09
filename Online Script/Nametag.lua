local Nametag = {}

local nametagRegistry = {}
local originalNametagContents = {}

function Nametag.scan()
    nametagRegistry = {}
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
                if nametagRegistry[key] then
                    local i = 2
                    while nametagRegistry[key .. " (" .. i .. ")"] do
                        i = i + 1
                    end
                    key = key .. " (" .. i .. ")"
                end
                nametagRegistry[key] = {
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
                if child.Name == "Nametags" then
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
    for name, _ in pairs(nametagRegistry) do
        table.insert(names, name)
    end
    table.sort(names)

    return names, found
end

local function saveOriginalNametag(name)
    if originalNametagContents[name] then return end
    local entry = nametagRegistry[name]
    if not entry then return end

    local saved = {
        children = {},
        name = nil,
        desc = nil,
        creator = nil,
        header = nil,
        instances = nil,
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
        end
        if data.UIInfo then
            saved.header = data.UIInfo.Header
        end
        if data.Instances then
            saved.instances = {}
            for i, inst in ipairs(data.Instances) do
                local copy = {}
                for k, v in pairs(inst) do
                    if typeof(v) == "Instance" then
                        copy[k] = v:Clone()
                    else
                        copy[k] = v
                    end
                end
                saved.instances[i] = copy
            end
        end
    end

    originalNametagContents[name] = saved
end

function Nametag.replace(targetName, donorName)
    local targetEntry = nametagRegistry[targetName]
    local donorEntry = nametagRegistry[donorName]
    if not targetEntry or not donorEntry then
        return false, "Nametag not found in registry"
    end

    saveOriginalNametag(targetName)

    local donorChildren = donorEntry.module:GetChildren()
    for _, child in ipairs(targetEntry.module:GetChildren()) do
        child:Destroy()
    end
    for _, child in ipairs(donorChildren) do
        local clone = child:Clone()
        clone.Parent = targetEntry.module
    end

    local okTarget, targetData = pcall(require, targetEntry.module)
    local okDonor, donorData = pcall(require, donorEntry.module)

    if okTarget and okDonor and type(targetData) == "table" and type(donorData) == "table" then
        if donorData.AppearanceInfo then
            targetData.AppearanceInfo = targetData.AppearanceInfo or {}
            for k, v in pairs(donorData.AppearanceInfo) do
                targetData.AppearanceInfo[k] = v
            end
        end

        if donorData.UIInfo and donorData.UIInfo.Header ~= nil then
            targetData.UIInfo = targetData.UIInfo or {}
            targetData.UIInfo.Header = donorData.UIInfo.Header
        end

        if donorData.Instances then
            targetData.Instances = {}
            for i, inst in ipairs(donorData.Instances) do
                local copy = {}
                for k, v in pairs(inst) do
                    copy[k] = v
                end
                targetData.Instances[i] = copy
            end
        end
    end

    return true, "Replaced Nametag '" .. targetName .. "' with '" .. donorName .. "'"
end

function Nametag.restore(targetName)
    local saved = originalNametagContents[targetName]
    if not saved then
        return false, "Original not saved"
    end
    local entry = nametagRegistry[targetName]
    if not entry then
        return false, "Module not found"
    end

    for _, child in ipairs(entry.module:GetChildren()) do
        child:Destroy()
    end

    for _, clone in pairs(saved.children or {}) do
        local newClone = clone:Clone()
        newClone.Parent = entry.module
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

        if saved.instances then
            data.Instances = saved.instances
        end
    end

    return true, "Restored Nametag '" .. targetName .. "'"
end

return Nametag
