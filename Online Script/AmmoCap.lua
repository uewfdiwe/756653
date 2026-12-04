local AmmoCap = {}

function AmmoCap.apply()
    local Tools = game:GetService("ReplicatedStorage"):FindFirstChild("Tools")
    if not Tools then
        return false, 0, 0
    end

    local updated = 0
    local failed = 0

    for _, obj in ipairs(Tools:GetDescendants()) do
        if obj:IsA("ModuleScript") then
            local ok, module = pcall(require, obj)
            if ok and type(module) == "table" and module.Tasks then
                for _, task in ipairs(module.Tasks) do
                    if task.ResourceInfo and task.ResourceInfo.Cap then
                        pcall(function()
                            task.ResourceInfo.Cap = 999999
                        end)
                        updated = updated + 1
                    end
                end
            elseif not ok then
                failed = failed + 1
            end
        end
    end

    return true, updated, failed
end

return AmmoCap
