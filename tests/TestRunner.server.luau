--!strict

local RunService = game:GetService("RunService")

if not RunService:IsStudio() then
    return
end

print("[TestRunner] Starting unit tests")

local passed = 0
local failed = 0

for _, module in ipairs(script.Parent.unit:GetChildren()) do
    if module:IsA("ModuleScript") then
        local success, result = pcall(function()
            local test = require(module)
            test()
        end)

        if success then
            passed += 1
            print("[PASS] " .. module.Name)
        else
            failed += 1
            warn("[FAIL] " .. module.Name)
            warn(result)
        end
    end
end

print(string.format("[TestRunner] Passed: %d | Failed: %d", passed, failed))

if failed > 0 then
    error("[TestRunner] Unit tests failed")
end
