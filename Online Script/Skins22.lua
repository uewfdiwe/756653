local Skins = {}

local skinRegistry = {}
local originalSkinContents = {}

local allowedTools = {
    GrappleHook = true,
    DecoyGrenade = true,
    Decoy = true,
    Flashlight = true,
    Lantern = true,
    Compass = true,
    Radar = true,
    Radio = true,
    Timer = true
}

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
                    while skinRegistry[key .. " (" .. i .. ")"] do i = i + 1 end
                    key = key .. " (" .. i .. ")"
                end
                skinRegistry[key] = { 
                    module = child, 
                    path = pathPrefix .. "." .. child.Name, 
                    realName = child.Name 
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
                if child.Name == "Skins" or child.Name == "Variants" then
                    collectModules(child, pathPrefix .. "." .. child.Name)
                else
                    walk(child, pathPrefix .. "." .. child.Name, depth + 1)
                end
            end
        end
    end

    for _, root in ipairs(roots) do
        if root then
            pcall(function() walk(root, "ReplicatedStorage.Items." .. root.Name, 0) end)
        end
    end

    local names = {}
    for name, _ in pairs(skinRegistry) do table.insert(names, name) end
    table.sort(names)

    return names, found
end

local function saveOriginalSkin(name)
    if originalSkinContents[name] then return end
    local entry = skinRegistry[name]
    if not entry then return end

    local saved = { children = {}, appearance = nil }
    for _, child in ipairs(entry.module:GetChildren()) do
        saved.children[child.Name] = child:Clone()
    end

    local ok, data = pcall(require, entry.module)
    if ok and type(data) == "table" and data.AppearanceInfo then
        saved.appearance = {}
        for k, v in pairs(data.AppearanceInfo) do
            saved.appearance[k] = v
        end
    end

    -- Сохраняем оригинальные папки инструмента (если они есть)
    local toolsFolder = game:GetService("ReplicatedStorage"):FindFirstChild("Tools")
    if toolsFolder then
        local toolModule = toolsFolder:FindFirstChild(name)
        if toolModule then
            saved.toolChildren = {}
            for _, child in ipairs(toolModule:GetChildren()) do
                if child.Name == "Character" or child.Name == "Viewmodel" then
                    saved.toolChildren[child.Name] = child:Clone()
                end
            end
        end
    end

    originalSkinContents[name] = saved
end

function Skins.replace(targetName, donorName, variantName)
    local targetEntry = skinRegistry[targetName]
    local donorEntry = skinRegistry[donorName]
    if not targetEntry or not donorEntry then
        return false, "Skin not found in registry"
    end

    saveOriginalSkin(targetName)

    -- 1. Меняем сам модуль скина (в Items)
    local sourceModule = donorEntry.module
    local variantsFolder = donorEntry.module:FindFirstChild("Variants")
    
    if variantsFolder and variantName and variantName ~= "" then
        local var = variantsFolder:FindFirstChild(variantName)
        if var then sourceModule = var end
    end

    local donorChildren = sourceModule:GetChildren()
    if #donorChildren == 0 then return false, "Donor has no children" end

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

    -- Копируем AppearanceInfo (Name, Desc, Creator)
    local okTarget, targetData = pcall(require, targetEntry.module)
    local okDonor, donorData = pcall(require, donorEntry.module)

    if okTarget and okDonor and type(targetData) == "table" and type(donorData) == "table" then
        if donorData.AppearanceInfo then
            targetData.AppearanceInfo = targetData.AppearanceInfo or {}
            for k, v in pairs(donorData.AppearanceInfo) do
                targetData.AppearanceInfo[k] = v
            end
        end
    end

    -- 2. Меняем инструмент в Tools (если он разрешен)
    local toolStatus = "No tool replaced."
    if allowedTools[targetName] then
        local toolsFolder = game:GetService("ReplicatedStorage"):FindFirstChild("Tools")
        if toolsFolder then
            local targetTool = toolsFolder:FindFirstChild(targetName)
            local donorTool = toolsFolder:FindFirstChild(donorName)

            if targetTool and donorTool then
                local replacedFolders = 0
                for _, folderName in ipairs({"Character", "Viewmodel"}) do
                    local targetFolder = targetTool:FindFirstChild(folderName)
                    local donorFolder = donorTool:FindFirstChild(folderName)

                    if targetFolder then targetFolder:Destroy() end

                    if donorFolder then
                        local clone = donorFolder:Clone()
                        clone.Parent = targetTool
                        replacedFolders = replacedFolders + 1
                    end
                end
                if replacedFolders > 0 then
                    toolStatus = string.format("Tool '%s' replaced (%d folders).", targetName, replacedFolders)
                end
            end
        end
    end

    return true, string.format("Skin '%s' replaced. %s", targetName, toolStatus)
end

function Skins.getVariants(donorName)
    local entry = skinRegistry[donorName]
    if not entry then return {} end
    
    local variants = {}
    local variantsFolder = entry.module:FindFirstChild("Variants")
    if variantsFolder then
        for _, child in ipairs(variantsFolder:GetChildren()) do
            if child:IsA("Folder") then table.insert(variants, child.Name) end
        end
    end
    table.sort(variants)
    return variants
end

function Skins.restore(targetName)
    local saved = originalSkinContents[targetName]
    if not saved then return false, "Original not saved" end
    local entry = skinRegistry[targetName]
    if not entry then return false, "Module not found" end

    -- 1. Восстанавливаем модуль скина
    for _, child in ipairs(entry.module:GetChildren()) do
        child:Destroy()
    end

    for _, clone in pairs(saved.children or {}) do
        local newClone = clone:Clone()
        newClone.Parent = entry.module
    end

    local ok, data = pcall(require, entry.module)
    if ok and type(data) == "table" and saved.appearance then
        data.AppearanceInfo = data.AppearanceInfo or {}
        for k, v in pairs(saved.appearance) do
            data.AppearanceInfo[k] = v
        end
    end

    -- 2. Восстанавливаем инструмент (если он был изменен)
    if saved.toolChildren then
        local toolsFolder = game:GetService("ReplicatedStorage"):FindFirstChild("Tools")
        if toolsFolder then
            local targetTool = toolsFolder:FindFirstChild(targetName)
            if targetTool then
                for _, folderName in ipairs({"Character", "Viewmodel"}) do
                    local targetFolder = targetTool:FindFirstChild(folderName)
                    if targetFolder then targetFolder:Destroy() end
                end
                for name, clone in pairs(saved.toolChildren) do
                    local newClone = clone:Clone()
                    newClone.Parent = targetTool
                end
            end
        end
    end

    return true, "Restored '" .. targetName .. "' and its Tool."
end

return Skins
