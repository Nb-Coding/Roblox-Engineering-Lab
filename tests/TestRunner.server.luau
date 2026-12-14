--!strict

local RunService = game:GetService("RunService")

if not RunService:IsStudio() then
    return
end

local unitFolder = script.Parent.unit

local passed = 0
local failed = 0
local loadFailed = 0

print("[TestRunner] Starting unit tests")

for _, moduleScript in ipairs(unitFolder:GetChildren()) do
    if not moduleScript:IsA("ModuleScript") then
        continue
    end

    -- Load the test suite
    local loaded, testCases = pcall(function()
        return require(moduleScript)
    end)

    if not loaded or type(testCases) ~= "table" then
        loadFailed += 1

        warn("[LOAD FAIL] " .. moduleScript.Name)
        warn(tostring(testCases))

        continue
    end

    -- Run each test case independently
    for index, testCase in ipairs(testCases) do
        if
            type(testCase) ~= "table"
            or type(testCase.name) ~= "string"
            or type(testCase.run) ~= "function"
        then
            failed += 1

            warn(
                string.format("[FAIL] %s: Invalid test case at index %d", moduleScript.Name, index)
            )

            continue
        end

        local success, errorMessage = pcall(testCase.run)

        if success then
            passed += 1
            print("[PASS] " .. testCase.name)
        else
            failed += 1
            warn("[FAIL] " .. testCase.name)
            warn(tostring(errorMessage))
        end
    end
end

local total = passed + failed

print(
    string.format(
        "[TestRunner] Total: %d | Passed: %d | Failed: %d | Load failed: %d",
        total,
        passed,
        failed,
        loadFailed
    )
)

if failed > 0 or loadFailed > 0 then
    error("[TestRunner] Unit tests failed")
end

if total == 0 then
    error("[TestRunner] No tests executed")
end
