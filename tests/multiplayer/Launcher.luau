--!strict

-- Starts a test server with two clients, runs the scenarios and returns the result as
-- JSON. It needs plugin permissions (Command Bar in edit mode). The temporary scripts
-- are removed afterwards; do not save the place while it runs.

local HttpService = game:GetService("HttpService")
local StudioTestService = game:GetService("StudioTestService") :: any

local Launcher = {}

-- mode "final-check" runs only the log filter and position sync checks
function Launcher.run(mode: string?): string
    local folder = script.Parent :: Instance

    local server = Instance.new("Script")
    server.Name = "MpValidationServer"
    server.Source = [[
local StudioTestService = game:GetService("StudioTestService")
task.delay(600, function()
    StudioTestService:EndTest("timed out")
end)
local ok, result = pcall(function()
    local module = game.ServerScriptService.EngineeringLabTests.multiplayer.Scenarios
    return game:GetService("HttpService"):JSONEncode(require(module).run())
end)
StudioTestService:EndTest(if ok then result else "failed: " .. tostring(result))
]]

    local client = (folder:FindFirstChild("ClientProbe") :: Instance):Clone()
    client.Name = "MpValidationClient"

    server.Parent = game:GetService("ServerScriptService")
    client.Parent = game:GetService("StarterPlayer").StarterPlayerScripts

    local succeeded, result = pcall(function()
        return StudioTestService:ExecuteMultiplayerTestAsync(2, mode or "multiplayer-validation")
    end)

    server:Destroy()
    client:Destroy()

    if not succeeded then
        error(result, 0)
    end

    return if typeof(result) == "string" then result else HttpService:JSONEncode(result)
end

return Launcher
