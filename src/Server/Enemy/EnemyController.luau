--!strict

local Players = game:GetService("Players")

local EnemyBrain = require(script.Parent.EnemyBrain)
local EnemyConfig = require(script.Parent.EnemyConfig)

local EnemyController = {}

--Find the nearest player
local function findNearestTarget(origin: Vector3): (BasePart?, number?)
    local nearestRoot: BasePart? = nil
    local nearestDistance = EnemyConfig.DetectionRange

    for _, player in ipairs(Players:GetPlayers()) do
        local character = player.Character

        if not character then
            continue
        end

        local humanoid = character:FindFirstChildOfClass("Humanoid")
        local root = character:FindFirstChild("HumanoidRootPart")

        if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
            continue
        end

        local distance = (root.Position - origin).Magnitude

        if distance <= nearestDistance then
            nearestDistance = distance
            nearestRoot = root
        end
    end

    if nearestRoot == nil then
        return nil, nil
    end

    return nearestRoot, nearestDistance
end

--Control a single enemy
function EnemyController.run(enemy: Model): ()
    local humanoid = enemy:FindFirstChildOfClass("Humanoid")
    local root = enemy:FindFirstChild("HumanoidRootPart")

    if not humanoid or not root or not root:IsA("BasePart") then
        error("Invalid enemy model: " .. enemy.Name)
    end

    local brain = EnemyBrain.new()

    humanoid.MaxHealth = EnemyConfig.MaxHealth
    humanoid.Health = EnemyConfig.MaxHealth
    humanoid.WalkSpeed = EnemyConfig.WalkSpeed

    local previousState: string? = nil

    while enemy:IsDescendantOf(workspace) and humanoid.Parent == enemy and root.Parent == enemy do
        local targetRoot, targetDistance = findNearestTarget(root.Position)
        local state = brain.update(humanoid.Health, targetDistance)

        -- Log state changes
        if state ~= previousState then
            print("[EnemyAI] " .. enemy.Name .. ":" .. state)
            enemy:SetAttribute("AIState", state)
            previousState = state
        end

        -- Execute the selected behavior
        if state == "Dead" then
            humanoid:MoveTo(root.Position)
            break
        elseif state == "Chase" and targetRoot then
            humanoid:MoveTo(targetRoot.Position)
        else
            humanoid:MoveTo(root.Position)
        end

        task.wait(EnemyConfig.UpdateInterval)
    end
end

return EnemyController
