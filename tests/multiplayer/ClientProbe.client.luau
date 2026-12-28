--!strict

-- Client side of the multiplayer validation. It stays inert under ServerScriptService;
-- the launcher copies it to StarterPlayerScripts for the duration of one test session.
-- See tests/multiplayer/README.md.

local LogService = game:GetService("LogService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StudioTestService = game:GetService("StudioTestService") :: any

local player = Players.LocalPlayer
local remote = ReplicatedStorage:WaitForChild("MpValidation", 120) :: RemoteEvent

-- AIState changes of each enemy, as this client received them
local stateLog: { [string]: { string } } = {}
local errors: { string } = {}

LogService.MessageOut:Connect(function(message, messageType)
    if messageType == Enum.MessageType.MessageError and #errors < 10 then
        table.insert(errors, message)
    end
end)

local function watch(instance: Instance): ()
    if not instance:IsA("Model") or not string.find(instance.Name, "^MpEnemy") then
        return
    end

    local log: { string } = {}
    stateLog[instance.Name] = log

    local function record(): ()
        local state = instance:GetAttribute("AIState")

        if typeof(state) == "string" and log[#log] ~= state then
            table.insert(log, state)
        end
    end

    instance:GetAttributeChangedSignal("AIState"):Connect(record)
    record()
end

workspace.DescendantAdded:Connect(watch)

for _, instance in ipairs(workspace:GetDescendants()) do
    watch(instance)
end

local function snapshot()
    local character = player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local enemies = {}

    for _, instance in ipairs(workspace:GetDescendants()) do
        if instance:IsA("Model") and string.find(instance.Name, "^MpEnemy") then
            local enemyRoot = instance:FindFirstChild("HumanoidRootPart")

            enemies[instance.Name] = {
                state = instance:GetAttribute("AIState"),
                position = if enemyRoot and enemyRoot:IsA("BasePart")
                    then { enemyRoot.Position.X, enemyRoot.Position.Y, enemyRoot.Position.Z }
                    else nil,
            }
        end
    end

    return {
        -- The server clock as estimated by this client, at the moment of reading
        serverTime = workspace:GetServerTimeNow(),
        enemies = enemies,
        stateLog = stateLog,
        errors = errors,
        hasCharacter = humanoid ~= nil and root ~= nil,
        health = humanoid and humanoid.Health,
        position = if root and root:IsA("BasePart")
            then { root.Position.X, root.Position.Y, root.Position.Z }
            else nil,
    }
end

remote.OnClientEvent:Connect(function(command: string, argument: any)
    local character = player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")

    if command == "walk" and humanoid then
        -- Movement simulated by the owning client, as with player input
        humanoid:MoveTo(argument)
    elseif command == "setLocalHealth" and humanoid then
        humanoid.Health = argument
    elseif command == "snapshot" then
        remote:FireServer("snapshot", argument, snapshot())
    elseif command == "leave" and StudioTestService:CanLeaveTest() then
        StudioTestService:LeaveTest()
    end
end)

remote:FireServer("ready")
