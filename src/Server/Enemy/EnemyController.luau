--!strict

local Players = game:GetService("Players")

local EnemyBrain = require(script.Parent.EnemyBrain)
local EnemyConfig = require(script.Parent.EnemyConfig)
local AttackCooldown = require(script.Parent.Parent.Combat.AttackCooldown)
local DamageService = require(script.Parent.Parent.Combat.DamageService)
local LineOfSight = require(script.Parent.Parent.Spatial.LineOfSight)

local EnemyController = {}

--Find the nearest player
local function findNearestTarget(enemy: Model, origin: Vector3): (BasePart?, number?)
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

        if
            distance <= nearestDistance
            and LineOfSight.hasClearLineOfSight(origin, root.Position, { enemy, character })
        then
            nearestDistance = distance
            nearestRoot = root
        end
    end

    if nearestRoot == nil then
        return nil, nil
    end

    return nearestRoot, nearestDistance
end

--Find an attackable humanoid within range of the enemy
local function findAttackableHumanoid(
    enemy: Model,
    enemyRoot: BasePart,
    targetRoot: BasePart
): Humanoid?
    local targetCharacter = targetRoot.Parent

    if not targetCharacter or not targetCharacter:IsA("Model") then
        return nil
    end

    if not targetCharacter:IsDescendantOf(workspace) then
        return nil
    end

    local targetHumanoid = targetCharacter:FindFirstChildOfClass("Humanoid")

    if not targetHumanoid or targetHumanoid.Health <= 0 then
        return nil
    end

    local targetDistance = (targetRoot.Position - enemyRoot.Position).Magnitude

    if targetDistance > EnemyConfig.AttackRange then
        return nil
    end

    if
        not LineOfSight.hasClearLineOfSight(
            enemyRoot.Position,
            targetRoot.Position,
            { enemy, targetCharacter }
        )
    then
        return nil
    end

    return targetHumanoid
end

--Control a single enemy
function EnemyController.run(enemy: Model): ()
    local humanoid = enemy:FindFirstChildOfClass("Humanoid")
    local root = enemy:FindFirstChild("HumanoidRootPart")

    if not humanoid or not root or not root:IsA("BasePart") then
        error("Invalid enemy model: " .. enemy.Name)
    end

    local brain = EnemyBrain.new()
    local attackCooldown = AttackCooldown.new(EnemyConfig.AttackCooldown)

    humanoid.MaxHealth = EnemyConfig.MaxHealth
    humanoid.Health = EnemyConfig.MaxHealth
    humanoid.WalkSpeed = EnemyConfig.WalkSpeed

    local previousState: string? = nil

    while enemy:IsDescendantOf(workspace) and humanoid.Parent == enemy and root.Parent == enemy do
        local targetRoot, targetDistance = findNearestTarget(enemy, root.Position)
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
        elseif state == "Attack" and targetRoot then
            humanoid:MoveTo(root.Position)

            local targetHumanoid = findAttackableHumanoid(enemy, root, targetRoot)

            if targetHumanoid and attackCooldown.tryAttack(time()) then
                local targetCharacter = targetRoot.Parent

                local targetName = if targetCharacter then targetCharacter.Name else targetRoot.Name

                local appliedDamage =
                    DamageService.applyDamage(targetHumanoid, EnemyConfig.AttackDamage)

                if appliedDamage > 0 then
                    print(
                        string.format(
                            "[Combat] %s -> %s | Damage: %.1f | HP: %.1f",
                            enemy.Name,
                            targetName,
                            appliedDamage,
                            targetHumanoid.Health
                        )
                    )
                end
            end
        else
            humanoid:MoveTo(root.Position)
        end

        task.wait(EnemyConfig.UpdateInterval)
    end
end

return EnemyController
