--!strict

-- INTEGRATION TEST: EnemyController with the real EnemyBrain, TargetMemory, LineOfSight,
-- DamageService, AttackCooldown and NavigationSession. Only path computation, waypoint
-- movement, the clock and the target list are simulated.

local ServerScriptService = game:GetService("ServerScriptService")

local EnemyController = require(ServerScriptService.EngineeringLab.Enemy.EnemyController)
local NavigationSession = require(ServerScriptService.EngineeringLab.Navigation.NavigationSession)

local Assert = require(script.Parent.Parent.helpers.Assert)

local WAIT_LIMIT_SECONDS = 2
local SETTLE_FRAMES = 5

-- Isolated from the areas used by the other specs
local base = Vector3.new(1000, 300, -1000)

type Controller = typeof(EnemyController.new(({} :: any) :: Model))

type Move = {
    target: Vector3,
    isDone: boolean,
    wasCancelled: boolean,
}

-- What one enemy asked its navigation to do
type Enemy = {
    model: Model,
    humanoid: Humanoid,
    controller: Controller,
    destinations: { Vector3 },
    computationCount: number,
    isComputationHeld: boolean,
    moves: { Move },
    stopCount: number,
    destroyCount: number,
}

type Context = {
    now: number,
    targets: { Model },
    newEnemy: (offset: Vector3) -> Enemy,
    newTarget: (offset: Vector3) -> Model,
    newWall: (offset: Vector3) -> (),
    dependencies: (enemy: Enemy) -> EnemyController.Dependencies,
    newModel: (name: string, offset: Vector3) -> (Model, Humanoid),
}

local function at(x: number, z: number): Vector3
    return Vector3.new(x, 0, z)
end

local function waitUntil(condition: () -> boolean, description: string): ()
    local deadline = time() + WAIT_LIMIT_SECONDS

    while not condition() do
        if time() >= deadline then
            error("Timed out waiting for " .. description, 0)
        end

        task.wait()
    end
end

local function settle(): ()
    for _ = 1, SETTLE_FRAMES do
        task.wait()
    end
end

local function moveTarget(target: Model, offset: Vector3): ()
    target:PivotTo(CFrame.new(base + offset))
end

local function humanoidOf(model: Model): Humanoid
    return model:FindFirstChildOfClass("Humanoid") :: Humanoid
end

local function waitForMove(enemy: Enemy, index: number): Move
    waitUntil(function()
        return enemy.moves[index] ~= nil
    end, `movement {index}`)

    return enemy.moves[index]
end

local function lastDestination(enemy: Enemy): Vector3?
    return enemy.destinations[#enemy.destinations]
end

local function withContext(runTest: (Context) -> ()): ()
    local folder = Instance.new("Folder")
    folder.Name = "EnemyControllerTestArea"
    folder.Parent = workspace

    local enemies: { Enemy } = {}
    local context = { now = 0, targets = {} } :: Context

    context.newModel = function(name: string, offset: Vector3): (Model, Humanoid)
        local model = Instance.new("Model")
        model.Name = name

        local root = Instance.new("Part")
        root.Name = "HumanoidRootPart"
        root.Size = Vector3.new(2, 2, 1)
        root.Position = base + offset
        root.Anchored = true
        root.Parent = model

        local humanoid = Instance.new("Humanoid")
        humanoid.RequiresNeck = false
        humanoid.BreakJointsOnDeath = false
        humanoid.Parent = model

        model.PrimaryPart = root
        model.Parent = folder

        return model, humanoid
    end

    context.newTarget = function(offset: Vector3): Model
        local model = context.newModel("TestTarget", offset)
        table.insert(context.targets, model)
        return model
    end

    context.newWall = function(offset: Vector3): ()
        local wall = Instance.new("Part")
        wall.Size = Vector3.new(1, 10, 10)
        wall.Position = base + offset
        wall.Anchored = true
        wall.Parent = folder
    end

    context.dependencies = function(enemy: Enemy): EnemyController.Dependencies
        local navigationDependencies: NavigationSession.Dependencies = {
            computeWaypoints = function(_start, destination)
                enemy.computationCount += 1

                while enemy.isComputationHeld do
                    task.wait()
                end

                return { PathWaypoint.new(destination, Enum.PathWaypointAction.Walk, "") }, nil
            end,
            getPosition = function()
                return base
            end,
            moveToWaypoint = function(waypoint, isCancellationRequested)
                local move: Move = {
                    target = waypoint.Position,
                    isDone = false,
                    wasCancelled = false,
                }
                table.insert(enemy.moves, move)

                while not move.isDone and not isCancellationRequested() do
                    task.wait()
                end

                move.wasCancelled = isCancellationRequested()

                return not move.wasCancelled
            end,
            getTime = function()
                return context.now
            end,
        }

        return {
            getTargets = function()
                return context.targets
            end,
            getTime = function()
                return context.now
            end,
            createNavigation = function(_humanoid)
                local session = NavigationSession.new(navigationDependencies)

                return {
                    setDestination = function(destination: Vector3): boolean
                        local accepted = session.setDestination(destination)

                        if accepted then
                            table.insert(enemy.destinations, destination)
                        end

                        return accepted
                    end,
                    stop = function()
                        enemy.stopCount += 1
                        session.stop()
                    end,
                    destroy = function()
                        enemy.destroyCount += 1
                        session.destroy()
                    end,
                    getStatus = session.getStatus,
                }
            end,
        }
    end

    context.newEnemy = function(offset: Vector3): Enemy
        local model, humanoid = context.newModel("TestEnemyUnit", offset)
        local enemy = {
            model = model,
            humanoid = humanoid,
            destinations = {},
            computationCount = 0,
            isComputationHeld = false,
            moves = {},
            stopCount = 0,
            destroyCount = 0,
        } :: Enemy

        enemy.controller = EnemyController.new(model, context.dependencies(enemy))
        table.insert(enemies, enemy)

        return enemy
    end

    local success, testError = pcall(function()
        runTest(context)
        return nil
    end)

    -- Leave no thread waiting, including after a failed assertion
    for _, enemy in ipairs(enemies) do
        enemy.isComputationHeld = false
        enemy.controller.destroy()

        for _, move in ipairs(enemy.moves) do
            move.isDone = true
        end
    end

    settle()
    folder:Destroy()

    if not success then
        error(tostring(testError), 0)
    end
end

return {
    {
        name = "ENC-001: Chase a visible target",
        run = function()
            withContext(function(context)
                local enemy = context.newEnemy(at(0, 0))
                context.newTarget(at(20, 0))

                Assert.equal(enemy.controller.step(), "Chase", "Visible target must be chased")
                Assert.equal(lastDestination(enemy), base + at(20, 0), "Destination")
                Assert.equal(enemy.model:GetAttribute("AIState"), "Chase", "State attribute")

                local move = waitForMove(enemy, 1)
                Assert.equal(move.target, base + at(20, 0), "Path must lead to the target")
            end)
        end,
    },
    {
        name = "ENC-002: Search right after losing sight",
        run = function()
            withContext(function(context)
                local enemy = context.newEnemy(at(0, 0))
                context.newTarget(at(20, 0))
                enemy.controller.step()
                local chaseMove = waitForMove(enemy, 1)

                context.newWall(at(10, 0))
                Assert.equal(enemy.controller.step(), "Search", "Hidden target must be searched")
                Assert.equal(enemy.stopCount, 1, "Chase objective must be invalidated")
                Assert.equal(lastDestination(enemy), base + at(20, 0), "Last seen position")

                local searchMove = waitForMove(enemy, 2)
                Assert.equal(chaseMove.wasCancelled, true, "Chase movement must be cancelled")
                Assert.equal(searchMove.wasCancelled, false, "Search movement must run")

                enemy.controller.step()
                enemy.controller.step()
                Assert.equal(enemy.stopCount, 1, "Must not stop again in the same state")
            end)
        end,
    },
    {
        name = "ENC-003: Use only the last seen position",
        run = function()
            withContext(function(context)
                local enemy = context.newEnemy(at(0, 0))
                local target = context.newTarget(at(20, 0))
                enemy.controller.step()

                context.newWall(at(10, 0))
                enemy.controller.step()

                -- The hidden target keeps moving
                for index = 1, 5 do
                    context.now = index * 0.6
                    moveTarget(target, at(20 + index, 0))
                    Assert.equal(enemy.controller.step(), "Search", "Must keep searching")
                end

                for _, destination in ipairs(enemy.destinations) do
                    Assert.equal(destination, base + at(20, 0), "Hidden position must not be used")
                end
            end)
        end,
    },
    {
        name = "ENC-004: Idle after reaching or forgetting the position",
        run = function()
            withContext(function(context)
                local arriving = context.newEnemy(at(0, 0))
                local expiring = context.newEnemy(at(0, 200))
                context.newTarget(at(20, 0))
                context.newTarget(at(20, 200))
                arriving.controller.step()
                expiring.controller.step()
                waitForMove(arriving, 1)
                waitForMove(expiring, 1)

                context.newWall(at(10, 0))
                context.newWall(at(10, 200))
                arriving.controller.step()
                expiring.controller.step()

                local searchMove = waitForMove(arriving, 2)
                searchMove.isDone = true
                waitUntil(function()
                    return arriving.controller.step() == "Idle"
                end, "arrival at the remembered position")

                context.now = 1
                Assert.equal(arriving.controller.step(), "Idle", "Memory must be cleared")

                context.now = 4.9
                Assert.equal(expiring.controller.step(), "Search", "Memory lasts 5 seconds")
                local stopsBefore = expiring.stopCount

                context.now = 5
                Assert.equal(expiring.controller.step(), "Idle", "Memory must expire")
                Assert.equal(expiring.stopCount, stopsBefore + 1, "Idle must stop movement")
                expiring.controller.step()
                Assert.equal(expiring.stopCount, stopsBefore + 1, "Stop only once")
            end)
        end,
    },
    {
        name = "ENC-005: Rediscover the target",
        run = function()
            withContext(function(context)
                local enemy = context.newEnemy(at(0, 0))
                local target = context.newTarget(at(20, 0))
                context.newWall(at(10, 0))

                -- Seen, then hidden behind the wall
                moveTarget(target, at(0, 20))
                enemy.controller.step()
                moveTarget(target, at(20, 0))
                Assert.equal(enemy.controller.step(), "Search", "Must search")

                moveTarget(target, at(0, 30))
                Assert.equal(enemy.controller.step(), "Chase", "Must chase again")
                Assert.equal(lastDestination(enemy), base + at(0, 30), "Current position")

                moveTarget(target, at(20, 0))
                Assert.equal(enemy.controller.step(), "Search", "Must search again")

                moveTarget(target, at(0, 5))
                Assert.equal(enemy.controller.step(), "Attack", "Must attack when close")
            end)
        end,
    },
    {
        name = "ENC-006: Attack and stop moving",
        run = function()
            withContext(function(context)
                local enemy = context.newEnemy(at(0, 0))
                local target = context.newTarget(at(20, 0))
                local targetHumanoid = humanoidOf(target)
                enemy.controller.step()
                local chaseMove = waitForMove(enemy, 1)

                -- Exactly at the attack range
                moveTarget(target, at(6, 0))
                Assert.equal(enemy.controller.step(), "Attack", "Must attack")
                waitUntil(function()
                    return chaseMove.wasCancelled
                end, "the movement to be cancelled")
                Assert.equal(targetHumanoid.Health, 90, "Damage must be applied")

                context.now = 1
                enemy.controller.step()
                enemy.controller.step()
                Assert.equal(targetHumanoid.Health, 90, "Cooldown must be respected")
                Assert.equal(enemy.stopCount, 1, "Must stop only once")
                Assert.equal(#enemy.destinations, 1, "Attack must not request movement")

                context.now = 1.5
                enemy.controller.step()
                Assert.equal(targetHumanoid.Health, 80, "Must attack after the cooldown")

                Instance.new("ForceField").Parent = target
                context.now = 3
                enemy.controller.step()
                Assert.equal(targetHumanoid.Health, 80, "ForceField must protect")
            end)
        end,
    },
    {
        name = "ENC-007: No damage through an obstacle",
        run = function()
            withContext(function(context)
                local enemy = context.newEnemy(at(0, 0))
                local target = context.newTarget(at(0, 20))
                local targetHumanoid = humanoidOf(target)
                context.newWall(at(3, 0))
                enemy.controller.step()

                -- Within attack range but behind the wall
                moveTarget(target, at(5, 0))
                Assert.equal(enemy.controller.step(), "Search", "Hidden target is not attacked")

                context.now = 2
                enemy.controller.step()
                Assert.equal(targetHumanoid.Health, 100, "No damage through the wall")
            end)
        end,
    },
    {
        name = "ENC-008: Invalidate the old path on target change",
        run = function()
            withContext(function(context)
                local enemy = context.newEnemy(at(0, 0))
                context.newTarget(at(20, 0))
                local second = context.newTarget(at(0, 30))

                enemy.isComputationHeld = true
                enemy.controller.step()
                waitUntil(function()
                    return enemy.computationCount == 1
                end, "the first computation")

                -- The second target becomes the nearest before the interval elapses
                moveTarget(second, at(0, 10))
                Assert.equal(enemy.controller.step(), "Chase", "Must keep chasing")
                Assert.equal(enemy.stopCount, 1, "Old target must be invalidated")
                Assert.equal(lastDestination(enemy), base + at(0, 10), "New destination")

                enemy.isComputationHeld = false
                waitForMove(enemy, 1)
                settle()
                Assert.equal(#enemy.moves, 1, "Stale path must not be followed")
                Assert.equal(enemy.moves[1].target, base + at(0, 10), "New path")

                enemy.controller.step()
                Assert.equal(enemy.stopCount, 1, "Same target must not be stopped again")
            end)
        end,
    },
    {
        name = "ENC-009: Death and removal while navigating",
        run = function()
            withContext(function(context)
                local target = context.newTarget(at(20, 0))
                local dyingWhilePlanning = context.newEnemy(at(0, 0))
                local dyingWhileMoving = context.newEnemy(at(0, 0))
                local removedWhilePlanning = context.newEnemy(at(0, 0))
                local removedWhileMoving = context.newEnemy(at(0, 0))

                -- The other enemies would block each other's line of sight
                for index, enemy in ipairs({
                    dyingWhileMoving,
                    removedWhilePlanning,
                    removedWhileMoving,
                }) do
                    enemy.model:PivotTo(CFrame.new(base + at(0, index * 4)))
                end

                dyingWhilePlanning.isComputationHeld = true
                removedWhilePlanning.isComputationHeld = true

                for _, enemy in ipairs({
                    dyingWhilePlanning,
                    dyingWhileMoving,
                    removedWhilePlanning,
                    removedWhileMoving,
                }) do
                    Assert.equal(enemy.controller.step(), "Chase", "Must chase")
                end

                local dyingMove = waitForMove(dyingWhileMoving, 1)
                local removedMove = waitForMove(removedWhileMoving, 1)
                waitUntil(function()
                    return dyingWhilePlanning.computationCount == 1
                        and removedWhilePlanning.computationCount == 1
                end, "computations")

                dyingWhilePlanning.humanoid.Health = 0
                dyingWhileMoving.humanoid.Health = 0
                removedWhilePlanning.model.Parent = nil
                removedWhileMoving.model:Destroy()

                -- Navigation must end without waiting for the next step
                waitUntil(function()
                    return dyingWhilePlanning.destroyCount == 1
                        and dyingWhileMoving.destroyCount == 1
                        and removedWhilePlanning.destroyCount == 1
                        and removedWhileMoving.destroyCount == 1
                end, "navigation to be destroyed")

                dyingWhilePlanning.isComputationHeld = false
                removedWhilePlanning.isComputationHeld = false
                settle()

                Assert.equal(#dyingWhilePlanning.moves, 0, "Dead enemy must not move")
                Assert.equal(#removedWhilePlanning.moves, 0, "Removed enemy must not move")
                Assert.equal(dyingMove.wasCancelled, true, "Movement must be cancelled")
                Assert.equal(removedMove.wasCancelled, true, "Movement must be cancelled")

                moveTarget(target, at(3, 0))

                for _, enemy in ipairs({ dyingWhilePlanning, removedWhileMoving }) do
                    Assert.equal(enemy.controller.step(), "Dead", "Must be finished")
                    Assert.equal(enemy.destroyCount, 1, "Destroy only once")
                    Assert.equal(#enemy.destinations, 1, "No further navigation")
                end

                Assert.equal(humanoidOf(target).Health, 100, "No attack after death")

                -- run keeps its blocking behavior and returns once the enemy is removed
                local running = context.newEnemy(at(0, -20))
                running.controller.destroy()
                running.destroyCount = 0
                local hasReturned = false

                task.spawn(function()
                    EnemyController.run(running.model, context.dependencies(running))
                    hasReturned = true
                end)

                Assert.equal(hasReturned, false, "run must keep controlling the enemy")
                running.model:Destroy()
                waitUntil(function()
                    return hasReturned
                end, "run to return")
                Assert.equal(running.destroyCount, 1, "run must destroy its navigation")
            end)
        end,
    },
    {
        name = "ENC-010: Independent enemy instances",
        run = function()
            withContext(function(context)
                local first = context.newEnemy(at(0, 0))
                local second = context.newEnemy(at(0, 200))
                context.newTarget(at(20, 0))
                context.newTarget(at(20, 200))
                first.controller.step()
                second.controller.step()
                local secondMove = waitForMove(second, 1)

                context.newWall(at(10, 0))
                Assert.equal(first.controller.step(), "Search", "First lost its target")
                Assert.equal(second.controller.step(), "Chase", "Second still sees its own")

                first.humanoid.Health = 0
                Assert.equal(first.controller.step(), "Dead", "First must die")
                Assert.equal(second.controller.step(), "Chase", "Second must not be affected")
                Assert.equal(secondMove.wasCancelled, false, "Second keeps moving")
                Assert.equal(second.stopCount, 0, "Second must not be stopped")
                Assert.equal(second.destroyCount, 0, "Second must not be destroyed")
            end)
        end,
    },
    {
        name = "ENC-011: Keep chasing when arrived out of range",
        run = function()
            withContext(function(context)
                local enemy = context.newEnemy(at(0, 0))
                local target = context.newTarget(at(20, 0))
                enemy.controller.step()
                waitForMove(enemy, 1).isDone = true

                -- The enemy stays at its place, and the target moved less than 4 studs
                context.now = 1
                moveTarget(target, at(22, 0))
                waitUntil(function()
                    enemy.controller.step()
                    return #enemy.destinations == 2
                end, "a new path to the target")

                Assert.equal(lastDestination(enemy), base + at(22, 0), "Current position")
            end)
        end,
    },
    {
        name = "ENC-012: Keep the current target at a similar distance",
        run = function()
            withContext(function(context)
                local enemy = context.newEnemy(at(0, 0))
                context.newTarget(at(20, 0))
                local other = context.newTarget(at(0, 21))
                enemy.controller.step()

                for index = 1, 6 do
                    context.now = index * 0.6
                    moveTarget(other, at(0, if index % 2 == 0 then 21 else 18))
                    enemy.controller.step()
                end

                Assert.equal(enemy.stopCount, 0, "Target must not change")
                Assert.equal(#enemy.destinations, 1, "Path must not change")
            end)

            withContext(function(context)
                local enemy = context.newEnemy(at(0, 0))
                local first = context.newTarget(at(4, 0))
                local other = context.newTarget(at(0, 5))
                enemy.controller.step()

                moveTarget(other, at(0, 3))
                context.now = 1.5
                enemy.controller.step()

                Assert.equal(humanoidOf(first).Health, 80, "Must keep attacking the first")
                Assert.equal(humanoidOf(other).Health, 100, "Must not attack the other")
            end)
        end,
    },
    {
        name = "ENC-013: Switch to a clearly nearer target",
        run = function()
            withContext(function(context)
                local enemy = context.newEnemy(at(0, 0))
                context.newTarget(at(20, 0))
                local other = context.newTarget(at(0, 30))
                enemy.controller.step()

                context.now = 1
                moveTarget(other, at(0, 17.1))
                enemy.controller.step()
                Assert.equal(enemy.stopCount, 0, "2.9 studs nearer is not enough")

                moveTarget(other, at(0, 17))
                enemy.controller.step()
                Assert.equal(enemy.stopCount, 1, "3 studs nearer must switch")
                Assert.equal(lastDestination(enemy), base + at(0, 17), "New target")
            end)
        end,
    },
    {
        name = "ENC-014: Switch away from an invalid target",
        run = function()
            local invalidations: { [string]: (Context, Model) -> () } = {
                dead = function(_context, target)
                    humanoidOf(target).Health = 0
                end,
                removed = function(_context, target)
                    target.Parent = nil
                end,
                hidden = function(context, _target)
                    context.newWall(at(10, 0))
                end,
                outOfRange = function(_context, target)
                    moveTarget(target, at(70, 0))
                end,
            }

            for kind, invalidate in pairs(invalidations) do
                withContext(function(context)
                    local enemy = context.newEnemy(at(0, 0))
                    local first = context.newTarget(at(20, 0))
                    context.newTarget(at(0, 30))
                    enemy.controller.step()

                    invalidate(context, first)
                    Assert.equal(enemy.controller.step(), "Chase", `{kind}: must chase`)
                    Assert.equal(lastDestination(enemy), base + at(0, 30), `{kind}: other target`)
                end)
            end
        end,
    },
    {
        name = "ENC-015: Attack targets between 5.5 and 6 studs",
        run = function()
            withContext(function(context)
                local enemy = context.newEnemy(at(0, 0))
                local target = context.newTarget(at(5.8, 0))

                Assert.equal(enemy.controller.step(), "Attack", "5.8 studs must be attacked")
                Assert.equal(humanoidOf(target).Health, 90, "Damage must be applied")
            end)
        end,
    },
    {
        name = "ENC-016: Hold Attack briefly without damage out of range",
        run = function()
            withContext(function(context)
                local enemy = context.newEnemy(at(0, 0))
                local target = context.newTarget(at(5, 0))
                enemy.controller.step()

                local health = humanoidOf(target)

                -- The cooldown is ready, so only the distance prevents damage
                context.now = 2
                moveTarget(target, at(6.5, 0))
                Assert.equal(enemy.controller.step(), "Attack", "Must hold")
                context.now = 2.5
                Assert.equal(enemy.controller.step(), "Attack", "Must still hold")
                Assert.equal(health.Health, 90, "No damage beyond 6 studs")
                Assert.equal(#enemy.destinations, 0, "Must not move while holding")

                context.now = 2.7
                Assert.equal(enemy.controller.step(), "Chase", "Grace has elapsed")
                Assert.equal(health.Health, 90, "No damage beyond 6 studs")
                Assert.equal(lastDestination(enemy), base + at(6.5, 0), "Must chase")
            end)
        end,
    },
    {
        name = "ENC-017: Returning into range resets the grace timer",
        run = function()
            withContext(function(context)
                local enemy = context.newEnemy(at(0, 0))
                local target = context.newTarget(at(5, 0))
                enemy.controller.step()

                for _, sample in ipairs({
                    { 0, 6.5 },
                    { 0.5, 5.9 },
                    { 1, 6.5 },
                    { 1.5, 6.5 },
                }) do
                    context.now = sample[1]
                    moveTarget(target, at(sample[2], 0))
                    Assert.equal(enemy.controller.step(), "Attack", `Attack at {sample[1]}`)
                end

                context.now = 1.7
                Assert.equal(enemy.controller.step(), "Chase", "Grace has elapsed")
            end)
        end,
    },
    {
        name = "ENC-018: Chase at once beyond 7 studs",
        run = function()
            withContext(function(context)
                local enemy = context.newEnemy(at(0, 0))
                local target = context.newTarget(at(5, 0))
                enemy.controller.step()

                moveTarget(target, at(7.1, 0))
                Assert.equal(enemy.controller.step(), "Chase", "Beyond 7 studs")
            end)
        end,
    },
    {
        name = "ENC-019: Death and lost sight during the grace period",
        run = function()
            withContext(function(context)
                local dying = context.newEnemy(at(0, 0))
                local blind = context.newEnemy(at(0, 200))
                local first = context.newTarget(at(5, 0))
                local second = context.newTarget(at(5, 200))
                dying.controller.step()
                blind.controller.step()

                moveTarget(first, at(6.5, 0))
                moveTarget(second, at(6.5, 200))
                Assert.equal(dying.controller.step(), "Attack", "Must hold")
                Assert.equal(blind.controller.step(), "Attack", "Must hold")

                dying.humanoid.Health = 0
                context.newWall(at(3, 200))
                Assert.equal(dying.controller.step(), "Dead", "Death takes priority")
                Assert.equal(blind.controller.step(), "Search", "Lost sight takes priority")
            end)
        end,
    },
    {
        name = "ENC-020: A new target does not inherit the grace period",
        run = function()
            withContext(function(context)
                local enemy = context.newEnemy(at(0, 0))
                local first = context.newTarget(at(5, 0))
                local second = context.newTarget(at(0, 8))
                enemy.controller.step()

                moveTarget(first, at(6.4, 0))
                moveTarget(second, at(0, 6.6))
                Assert.equal(enemy.controller.step(), "Attack", "Must hold the first")

                humanoidOf(first).Health = 0
                Assert.equal(enemy.controller.step(), "Chase", "The second was never in range")

                -- In range once, the second gets a grace period of its own
                context.now = 0.8
                moveTarget(second, at(0, 5))
                Assert.equal(enemy.controller.step(), "Attack", "Must attack the second")
                moveTarget(second, at(0, 6.5))
                Assert.equal(enemy.controller.step(), "Attack", "Must hold the second")
                context.now = 1.5
                Assert.equal(enemy.controller.step(), "Chase", "Its grace has elapsed")
            end)
        end,
    },
}
