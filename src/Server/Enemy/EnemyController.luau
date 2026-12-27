--!strict

local Players = game:GetService("Players")

local EnemyBrain = require(script.Parent.EnemyBrain)
local EnemyConfig = require(script.Parent.EnemyConfig)
local AttackCooldown = require(script.Parent.Parent.Combat.AttackCooldown)
local DamageService = require(script.Parent.Parent.Combat.DamageService)
local NavigationSession = require(script.Parent.Parent.Navigation.NavigationSession)
local LineOfSight = require(script.Parent.Parent.Spatial.LineOfSight)
local TargetMemory = require(script.Parent.Parent.Spatial.TargetMemory)

local EnemyController = {}

-- The part of NavigationSession that the controller uses
export type Navigation = {
    setDestination: (destination: Vector3) -> boolean,
    stop: () -> (),
    destroy: () -> (),
    getStatus: () -> (NavigationSession.Status, string?),
}

export type Dependencies = {
    -- Characters that may be targeted
    getTargets: () -> { Model },
    getTime: () -> number,
    createNavigation: (humanoid: Humanoid) -> Navigation,
}

local function getPlayerCharacters(): { Model }
    local characters = {}

    for _, player in ipairs(Players:GetPlayers()) do
        if player.Character then
            table.insert(characters, player.Character)
        end
    end

    return characters
end

local function createDefaultDependencies(): Dependencies
    return {
        getTargets = getPlayerCharacters,
        getTime = time,
        createNavigation = function(humanoid): Navigation
            return NavigationSession.new(NavigationSession.createHumanoidDependencies(humanoid))
        end,
    }
end

local function isAlive(character: Model): boolean
    local humanoid = character:FindFirstChildOfClass("Humanoid")

    return character:IsDescendantOf(workspace) and humanoid ~= nil and humanoid.Health > 0
end

-- Choose a visible target: the current one, unless another is clearly nearer
local function selectTarget(
    enemy: Model,
    origin: Vector3,
    characters: { Model },
    currentTarget: Model?
): (Model?, BasePart?, number?)
    local nearestCharacter: Model? = nil
    local nearestRoot: BasePart? = nil
    local nearestDistance = EnemyConfig.DetectionRange
    local currentRoot: BasePart? = nil
    local currentDistance = 0

    for _, character in ipairs(characters) do
        local root = character:FindFirstChild("HumanoidRootPart")

        if not isAlive(character) or not root or not root:IsA("BasePart") then
            continue
        end

        local distance = (root.Position - origin).Magnitude

        if
            distance > EnemyConfig.DetectionRange
            or not LineOfSight.hasClearLineOfSight(origin, root.Position, { enemy, character })
        then
            continue
        end

        if character == currentTarget then
            currentRoot = root
            currentDistance = distance
        end

        if distance <= nearestDistance then
            nearestCharacter = character
            nearestRoot = root
            nearestDistance = distance
        end
    end

    if currentRoot and currentDistance - nearestDistance < EnemyConfig.TargetSwitchDistance then
        return currentTarget, currentRoot, currentDistance
    end

    if not nearestRoot then
        return nil, nil, nil
    end

    return nearestCharacter, nearestRoot, nearestDistance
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

-- Creates the controller of a single enemy. Each call of step updates it once
-- without yielding.
function EnemyController.new(enemy: Model, dependencies: Dependencies?)
    local humanoid = enemy:FindFirstChildOfClass("Humanoid")
    local root = enemy:FindFirstChild("HumanoidRootPart")

    if not humanoid or not root or not root:IsA("BasePart") then
        error("Invalid enemy model: " .. enemy.Name)
    end

    local services = dependencies or createDefaultDependencies()
    local brain = EnemyBrain.new()
    local attackCooldown = AttackCooldown.new(EnemyConfig.AttackCooldown)
    local memory = TargetMemory.new(EnemyConfig.TargetMemoryDurationSeconds)

    humanoid.MaxHealth = EnemyConfig.MaxHealth
    humanoid.Health = EnemyConfig.MaxHealth
    humanoid.WalkSpeed = EnemyConfig.WalkSpeed

    -- Keep a nearby player's client from simulating the enemy.
    -- Fails harmlessly for an anchored root.
    pcall(function()
        root:SetNetworkOwner(nil)
    end)

    local navigation = services.createNavigation(humanoid)

    local previousState: string? = nil
    local chasedTarget: Model? = nil
    local currentTarget: Model? = nil
    local rememberedTarget: Model? = nil
    local refreshedAt = -math.huge
    local isNavigationDestroyed = false
    local isFinished = false
    local connections: { RBXScriptConnection } = {}

    local function endNavigation(): ()
        if not isNavigationDestroyed then
            isNavigationDestroyed = true
            navigation.destroy()
        end
    end

    local function destroy(): ()
        isFinished = true
        endNavigation()

        for _, connection in ipairs(connections) do
            connection:Disconnect()
        end

        table.clear(connections)
    end

    -- Navigation ends at once on death or removal, without waiting for the next step
    table.insert(connections, humanoid.Died:Connect(endNavigation))
    table.insert(
        connections,
        enemy.AncestryChanged:Connect(function()
            if not enemy:IsDescendantOf(workspace) then
                destroy()
            end
        end)
    )

    local function attack(targetRoot: BasePart): ()
        local targetHumanoid = findAttackableHumanoid(enemy, root, targetRoot)

        if not targetHumanoid or not attackCooldown.tryAttack(services.getTime()) then
            return
        end

        local targetCharacter = targetRoot.Parent
        local targetName = if targetCharacter then targetCharacter.Name else targetRoot.Name
        local appliedDamage = DamageService.applyDamage(targetHumanoid, EnemyConfig.AttackDamage)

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

    local function chase(targetCharacter: Model, targetRoot: BasePart, now: number): ()
        -- A new target invalidates the path to the previous one
        if chasedTarget and chasedTarget ~= targetCharacter then
            navigation.stop()
        end

        chasedTarget = targetCharacter

        -- The session ignores small target movements after arrival. If the enemy
        -- arrived and is still out of attack range, a fresh path is needed.
        if
            navigation.getStatus() == "Reached"
            and now - refreshedAt >= EnemyConfig.ArrivalRefreshInterval
        then
            refreshedAt = now
            navigation.stop()
        end

        navigation.setDestination(targetRoot.Position)
    end

    local function step(): string
        if isFinished then
            return "Dead"
        end

        if
            not enemy:IsDescendantOf(workspace)
            or humanoid.Parent ~= enemy
            or root.Parent ~= enemy
        then
            destroy()
            return "Dead"
        end

        local now = services.getTime()
        local targetCharacter: Model? = nil
        local targetRoot: BasePart? = nil
        local targetDistance: number? = nil

        if humanoid.Health > 0 then
            targetCharacter, targetRoot, targetDistance =
                selectTarget(enemy, root.Position, services.getTargets(), currentTarget)
        end

        if targetCharacter ~= currentTarget then
            brain.resetAttackGrace()
        end

        -- A target that is no longer visible or valid loses its priority
        currentTarget = targetCharacter

        if targetRoot then
            memory.remember(targetRoot.Position, now)
            rememberedTarget = targetCharacter
        elseif rememberedTarget and not isAlive(rememberedTarget) then
            -- There is nothing to search for once the target is dead or gone
            memory.clear()
            rememberedTarget = nil
        end

        local lastKnownPosition = memory.getLastKnownPosition(now)

        if previousState == "Search" and not targetRoot and navigation.getStatus() == "Reached" then
            memory.clear()
            lastKnownPosition = nil
        end

        local state = brain.update(humanoid.Health, targetDistance, lastKnownPosition ~= nil, now)

        if state ~= previousState then
            -- The objective of the previous state is no longer valid
            if previousState == "Chase" or previousState == "Search" then
                navigation.stop()
            end

            print("[EnemyAI] " .. enemy.Name .. ":" .. state)
            enemy:SetAttribute("AIState", state)
            previousState = state
            chasedTarget = nil
        end

        if state == "Dead" then
            destroy()
        elseif state == "Chase" and targetCharacter and targetRoot then
            chase(targetCharacter, targetRoot, now)
        elseif state == "Search" and lastKnownPosition then
            navigation.setDestination(lastKnownPosition)
        elseif state == "Attack" and targetRoot then
            attack(targetRoot)
        end

        return state
    end

    return {
        step = step,
        destroy = destroy,
    }
end

--Control a single enemy until it dies or is removed
function EnemyController.run(enemy: Model, dependencies: Dependencies?): ()
    local controller = EnemyController.new(enemy, dependencies)

    local succeeded, errorMessage = pcall(function()
        while controller.step() ~= "Dead" do
            task.wait(EnemyConfig.UpdateInterval)
        end
    end)

    controller.destroy()

    if not succeeded then
        error(errorMessage, 0)
    end
end

return EnemyController
