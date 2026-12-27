--!strict

local ServerScriptService = game:GetService("ServerScriptService")
local HumanoidMovement = require(ServerScriptService.EngineeringLab.Navigation.HumanoidMovement)
local Assert = require(script.Parent.Parent.helpers.Assert)

-- Isolated from the areas used by the line of sight and pathfinding specs
local testAreaCenter = Vector3.new(-1000, 200, -1000)
local startPosition = testAreaCenter + Vector3.new(-40, 4, 0)

local ARRIVAL_TOLERANCE_STUDS = 3
local STATIONARY_TOLERANCE_STUDS = 0.5
local RESPONSE_LIMIT_SECONDS = 0.25

type Rig = {
    model: Model,
    humanoid: Humanoid,
    root: BasePart,
}

type Movement = {
    thread: thread,
    isDone: boolean,
    succeeded: boolean,
    result: any,
    finishedAt: number,
}

local function createWaypoint(position: Vector3, action: Enum.PathWaypointAction?): PathWaypoint
    return PathWaypoint.new(position, action or Enum.PathWaypointAction.Walk, "")
end

local function horizontalDistance(first: Vector3, second: Vector3): number
    return Vector2.new(first.X - second.X, first.Z - second.Z).Magnitude
end

local function withTestRig(runTest: (Rig) -> ()): ()
    local testArea = Instance.new("Folder")
    testArea.Name = "HumanoidMovementTestArea"

    local floor = Instance.new("Part")
    floor.Name = "TestFloor"
    floor.Size = Vector3.new(120, 2, 40)
    floor.Position = testAreaCenter
    floor.Anchored = true
    floor.Parent = testArea

    local model = Instance.new("Model")
    model.Name = "MovementTestRig"

    local root = Instance.new("Part")
    root.Name = "HumanoidRootPart"
    root.Size = Vector3.new(2, 2, 1)
    root.Position = startPosition
    root.Parent = model

    local humanoid = Instance.new("Humanoid")
    humanoid.RigType = Enum.HumanoidRigType.R15
    humanoid.HipHeight = 2
    humanoid.RequiresNeck = false
    humanoid.BreakJointsOnDeath = false
    humanoid.WalkSpeed = 16
    humanoid.Parent = model

    model.PrimaryPart = root
    model.Parent = testArea
    testArea.Parent = workspace

    local success, testError = pcall(function()
        -- Keep a nearby player from taking over the physics of the rig
        root:SetNetworkOwner(nil)

        local landingDeadline = time() + 3

        repeat
            task.wait()
            assert(time() < landingDeadline, "Test rig did not land")
        until humanoid.FloorMaterial ~= Enum.Material.Air

        runTest({ model = model, humanoid = humanoid, root = root })
        return nil
    end)

    -- The model may have been removed from the test area by the test itself
    model:Destroy()
    testArea:Destroy()

    if not success then
        error(tostring(testError), 0)
    end
end

-- Runs a movement on its own thread so that a movement which never returns
-- fails the test instead of stalling the test runner.
local function startMovement(move: () -> any): Movement
    local movement = {
        isDone = false,
        succeeded = false,
        result = nil :: any,
        finishedAt = 0,
    } :: Movement

    movement.thread = task.spawn(function()
        movement.succeeded, movement.result = pcall(move)
        movement.finishedAt = time()
        movement.isDone = true
    end)

    return movement
end

local function awaitMovement(movement: Movement, limitSeconds: number): any
    local deadline = time() + limitSeconds

    while not movement.isDone do
        if time() >= deadline then
            task.cancel(movement.thread)
            error(string.format("Movement did not return within %.2fs", limitSeconds), 0)
        end

        task.wait()
    end

    if not movement.succeeded then
        error(tostring(movement.result), 0)
    end

    return movement.result
end

local function assertStationary(root: BasePart, message: string): ()
    local positionBefore = root.Position
    task.wait(1)
    local drift = horizontalDistance(positionBefore, root.Position)

    Assert.equal(
        drift < STATIONARY_TOLERANCE_STUDS,
        true,
        string.format("%s (drifted %.2f studs)", message, drift)
    )
end

return {
    {
        name = "HUM-001: Successful movement",
        run = function()
            withTestRig(function(rig)
                local goal = startPosition + Vector3.new(10, 0, 0)

                local movement = startMovement(function()
                    return HumanoidMovement.moveToWaypoint(rig.humanoid, createWaypoint(goal))
                end)

                Assert.equal(awaitMovement(movement, 4), true, "Movement must succeed")
                Assert.equal(
                    horizontalDistance(rig.root.Position, goal) < ARRIVAL_TOLERANCE_STUDS,
                    true,
                    "Humanoid must be at the waypoint"
                )
            end)
        end,
    },
    {
        name = "HUM-002: Dead humanoid",
        run = function()
            withTestRig(function(rig)
                rig.humanoid.Health = 0

                local movement = startMovement(function()
                    local goal = startPosition + Vector3.new(20, 0, 0)
                    return HumanoidMovement.moveToWaypoint(rig.humanoid, createWaypoint(goal))
                end)

                Assert.equal(
                    awaitMovement(movement, RESPONSE_LIMIT_SECONDS),
                    false,
                    "Dead humanoid must not move"
                )
                assertStationary(rig.root, "Dead humanoid must stay in place")
            end)
        end,
    },
    {
        name = "HUM-003: Cancellation before movement",
        run = function()
            withTestRig(function(rig)
                local movement = startMovement(function()
                    local goal = startPosition + Vector3.new(20, 0, 0)
                    local waypoint = createWaypoint(goal, Enum.PathWaypointAction.Jump)

                    return HumanoidMovement.moveToWaypoint(rig.humanoid, waypoint, function()
                        return true
                    end)
                end)

                Assert.equal(
                    awaitMovement(movement, RESPONSE_LIMIT_SECONDS),
                    false,
                    "Cancelled movement must fail"
                )
                Assert.equal(rig.humanoid.Jump, false, "Jump must not be started")
                assertStationary(rig.root, "Cancelled movement must not be started")
            end)
        end,
    },
    {
        name = "HUM-004: Cancellation during movement",
        run = function()
            withTestRig(function(rig)
                local goal = startPosition + Vector3.new(60, 0, 0)
                local cancellationRequested = false

                local movement = startMovement(function()
                    return HumanoidMovement.moveToWaypoint(
                        rig.humanoid,
                        createWaypoint(goal),
                        function()
                            return cancellationRequested
                        end
                    )
                end)

                task.wait(1)
                Assert.equal(movement.isDone, false, "Movement must still be running")

                local requestedAt = time()
                cancellationRequested = true

                Assert.equal(awaitMovement(movement, 2), false, "Cancelled movement must fail")

                local responseSeconds = movement.finishedAt - requestedAt
                print(string.format("[HUM-004] Response time: %.3fs", responseSeconds))

                Assert.equal(
                    responseSeconds < RESPONSE_LIMIT_SECONDS,
                    true,
                    "Cancellation must be handled quickly"
                )

                -- Allow the humanoid to brake before measuring drift
                task.wait(0.25)
                assertStationary(rig.root, "Cancelled movement must not continue")
                Assert.equal(
                    horizontalDistance(rig.root.Position, goal) > 30,
                    true,
                    "Humanoid must stop well short of the waypoint"
                )
            end)
        end,
    },
    {
        name = "HUM-005: Death during movement",
        run = function()
            withTestRig(function(rig)
                local movement = startMovement(function()
                    local goal = startPosition + Vector3.new(60, 0, 0)
                    return HumanoidMovement.moveToWaypoint(rig.humanoid, createWaypoint(goal))
                end)

                task.wait(0.5)
                rig.humanoid.Health = 0

                Assert.equal(
                    awaitMovement(movement, RESPONSE_LIMIT_SECONDS),
                    false,
                    "Movement must fail on death"
                )
            end)
        end,
    },
    {
        name = "HUM-006: Humanoid removal during movement",
        run = function()
            withTestRig(function(rig)
                local movement = startMovement(function()
                    local goal = startPosition + Vector3.new(60, 0, 0)
                    return HumanoidMovement.moveToWaypoint(rig.humanoid, createWaypoint(goal))
                end)

                task.wait(0.5)
                rig.model.Parent = nil

                Assert.equal(
                    awaitMovement(movement, RESPONSE_LIMIT_SECONDS),
                    false,
                    "Movement must fail on removal"
                )
            end)
        end,
    },
    {
        name = "HUM-007: Movement timeout",
        run = function()
            withTestRig(function(rig)
                local goal = startPosition + Vector3.new(20, 0, 0)
                rig.humanoid.WalkSpeed = 0

                local startedAt = time()
                local movement = startMovement(function()
                    return HumanoidMovement.moveToWaypoint(rig.humanoid, createWaypoint(goal))
                end)

                -- Calling MoveTo again restarts the engine's own timeout, so only the
                -- module's deadline can end this movement.
                local engineTimeoutRefresher = task.spawn(function()
                    while not movement.isDone do
                        task.wait(2)

                        if not movement.isDone then
                            rig.humanoid:MoveTo(goal)
                        end
                    end
                end)

                local success, result = pcall(awaitMovement, movement, 12)
                task.cancel(engineTimeoutRefresher)

                if not success then
                    error(tostring(result), 0)
                end

                local elapsedSeconds = movement.finishedAt - startedAt
                print(string.format("[HUM-007] Timed out after %.3fs", elapsedSeconds))

                Assert.equal(result, false, "Timed out movement must fail")
                Assert.equal(
                    elapsedSeconds > 7.5 and elapsedSeconds < 9.5,
                    true,
                    "Timeout must occur after about 8 seconds"
                )
            end)
        end,
    },
    {
        name = "HUM-008: Movement after previous cancellation",
        run = function()
            withTestRig(function(rig)
                local nextGoal = testAreaCenter + Vector3.new(0, 4, 0)
                local cancellationRequested = false
                local firstResult: boolean? = nil

                -- The second movement starts in the same frame the first one returns,
                -- so a leftover completion event would be received by it.
                local movement = startMovement(function()
                    local firstGoal = startPosition + Vector3.new(60, 0, 0)

                    firstResult = HumanoidMovement.moveToWaypoint(
                        rig.humanoid,
                        createWaypoint(firstGoal),
                        function()
                            return cancellationRequested
                        end
                    )

                    return HumanoidMovement.moveToWaypoint(rig.humanoid, createWaypoint(nextGoal))
                end)

                task.wait(0.5)
                cancellationRequested = true

                Assert.equal(awaitMovement(movement, 6), true, "Next movement must succeed")
                Assert.equal(firstResult, false, "First movement must be cancelled")
                Assert.equal(
                    horizontalDistance(rig.root.Position, nextGoal) < ARRIVAL_TOLERANCE_STUDS,
                    true,
                    "Humanoid must be at the next waypoint"
                )
            end)
        end,
    },
}
