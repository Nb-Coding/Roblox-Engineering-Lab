--!strict

-- INTEGRATION TEST, not a unit test.
-- Combines CancellationToken, PathFollower and HumanoidMovement with a real Humanoid.
-- It lives in the unit folder because TestRunner only runs specs found there.
-- Waypoints are built by hand so that the routes do not depend on PathfindingService.

local ServerScriptService = game:GetService("ServerScriptService")

local CancellationToken = require(ServerScriptService.EngineeringLab.Core.CancellationToken)
local HumanoidMovement = require(ServerScriptService.EngineeringLab.Navigation.HumanoidMovement)
local PathFollower = require(ServerScriptService.EngineeringLab.Navigation.PathFollower)

local Assert = require(script.Parent.Parent.helpers.Assert)

-- Isolated from the areas used by the other specs
local testAreaCenter = Vector3.new(-1000, 200, 1000)

local ARRIVAL_TOLERANCE_STUDS = 3
local STOPPING_TOLERANCE_STUDS = 3
local STATIONARY_TOLERANCE_STUDS = 0.5

type Token = typeof(CancellationToken.new())

type Navigation = {
    thread: thread,
    token: Token,
    isDone: boolean,
    succeeded: boolean,
    result: any,
    startedMoves: number,
    moveResults: { boolean },
    -- Distance to each waypoint at the moment its movement returned
    arrivalDistances: { number },
}

type Rig = {
    humanoid: Humanoid,
    root: BasePart,
    startNavigation: (waypoints: { PathWaypoint }, token: Token) -> Navigation,
}

local function pointAt(x: number, z: number): Vector3
    return testAreaCenter + Vector3.new(x, 4, z)
end

local function createWaypoints(positions: { Vector3 }): { PathWaypoint }
    local waypoints = {}

    for _, position in ipairs(positions) do
        table.insert(waypoints, PathWaypoint.new(position, Enum.PathWaypointAction.Walk, ""))
    end

    return waypoints
end

local function horizontalDistance(first: Vector3, second: Vector3): number
    return Vector2.new(first.X - second.X, first.Z - second.Z).Magnitude
end

local function horizontalSpeed(root: BasePart): number
    local velocity = root.AssemblyLinearVelocity
    return Vector2.new(velocity.X, velocity.Z).Magnitude
end

local function waitUntil(condition: () -> boolean, limitSeconds: number, description: string): ()
    local deadline = time() + limitSeconds

    while not condition() do
        if time() >= deadline then
            error(
                string.format("Timed out after %.1fs waiting for %s", limitSeconds, description),
                0
            )
        end

        task.wait()
    end
end

local function withTestRig(runTest: (Rig) -> ()): ()
    local testArea = Instance.new("Folder")
    testArea.Name = "NavigationCancellationTestArea"

    local floor = Instance.new("Part")
    floor.Name = "TestFloor"
    floor.Size = Vector3.new(120, 2, 60)
    floor.Position = testAreaCenter
    floor.Anchored = true
    floor.Parent = testArea

    local model = Instance.new("Model")
    model.Name = "NavigationTestRig"

    local root = Instance.new("Part")
    root.Name = "HumanoidRootPart"
    root.Size = Vector3.new(2, 2, 1)
    root.Position = pointAt(-40, 0)
    root.Parent = model

    local humanoid = Instance.new("Humanoid")
    humanoid.RigType = Enum.HumanoidRigType.R15
    humanoid.HipHeight = 2
    humanoid.RequiresNeck = false
    humanoid.WalkSpeed = 16
    humanoid.Parent = model

    model.PrimaryPart = root
    model.Parent = testArea
    testArea.Parent = workspace

    local navigations: { Navigation } = {}

    -- The same token function is handed to both modules
    local function startNavigation(waypoints: { PathWaypoint }, token: Token): Navigation
        local navigation = {
            token = token,
            isDone = false,
            succeeded = false,
            result = nil :: any,
            startedMoves = 0,
            moveResults = {},
            arrivalDistances = {},
        } :: Navigation

        local function moveToWaypoint(waypoint: PathWaypoint): boolean
            navigation.startedMoves += 1

            local reached =
                HumanoidMovement.moveToWaypoint(humanoid, waypoint, token.isCancellationRequested)

            table.insert(navigation.moveResults, reached)
            table.insert(
                navigation.arrivalDistances,
                horizontalDistance(root.Position, waypoint.Position)
            )

            return reached
        end

        navigation.thread = task.spawn(function()
            navigation.succeeded, navigation.result = pcall(function()
                return PathFollower.followWaypoints(
                    waypoints,
                    moveToWaypoint,
                    token.isCancellationRequested
                )
            end)
            navigation.isDone = true
        end)

        table.insert(navigations, navigation)

        return navigation
    end

    local success, testError = pcall(function()
        -- Pin the physics to the server so that a nearby player cannot take over
        root:SetNetworkOwner(nil)

        waitUntil(function()
            return humanoid.FloorMaterial ~= Enum.Material.Air
        end, 3, "the test rig to land")

        runTest({ humanoid = humanoid, root = root, startNavigation = startNavigation })
        return nil
    end)

    -- Stop whatever is still running, including after a failed assertion
    for _, navigation in ipairs(navigations) do
        navigation.token.cancel()

        if
            not pcall(waitUntil, function()
                return navigation.isDone
            end, 1, "navigation cleanup")
        then
            task.cancel(navigation.thread)
        end
    end

    testArea:Destroy()

    if not success then
        error(tostring(testError), 0)
    end
end

local function awaitNavigation(navigation: Navigation, limitSeconds: number): boolean
    waitUntil(function()
        return navigation.isDone
    end, limitSeconds, "navigation to return")

    if not navigation.succeeded then
        error(tostring(navigation.result), 0)
    end

    return navigation.result
end

-- Waits until the humanoid is measurably walking the leg that starts at legStart.
-- Velocity is used because MoveDirection stays zero while MoveTo drives a server NPC.
local function waitUntilWalking(
    rig: Rig,
    navigation: Navigation,
    move: number,
    legStart: Vector3
): ()
    waitUntil(function()
        return navigation.startedMoves == move
            and horizontalSpeed(rig.root) > rig.humanoid.WalkSpeed / 2
            and horizontalDistance(rig.root.Position, legStart) > 3
    end, 6, "the humanoid to be walking")
end

local function assertStopped(rig: Rig, message: string): ()
    waitUntil(function()
        return horizontalSpeed(rig.root) < 0.5
    end, 2, "the humanoid to stop")

    local positionBefore = rig.root.Position
    task.wait(0.5)
    local drift = horizontalDistance(positionBefore, rig.root.Position)

    Assert.equal(
        drift < STATIONARY_TOLERANCE_STUDS,
        true,
        string.format("%s (drifted %.2f studs)", message, drift)
    )
end

local function assertVisitedAll(navigation: Navigation, waypointCount: number): ()
    Assert.equal(navigation.startedMoves, waypointCount, "Every waypoint must be moved to")

    for index = 1, waypointCount do
        Assert.equal(navigation.moveResults[index], true, `Movement {index} must succeed`)

        local distance = navigation.arrivalDistances[index]
        Assert.equal(
            distance < ARRIVAL_TOLERANCE_STUDS,
            true,
            string.format("Waypoint %d must be reached (%.2f studs away)", index, distance)
        )
    end
end

return {
    {
        name = "NAV-001: Complete path without cancellation",
        run = function()
            withTestRig(function(rig)
                local waypoints = createWaypoints({
                    pointAt(-30, 0),
                    pointAt(-30, 10),
                    pointAt(-20, 10),
                })

                local navigation = rig.startNavigation(waypoints, CancellationToken.new())

                Assert.equal(awaitNavigation(navigation, 10), true, "Path must be completed")
                assertVisitedAll(navigation, 3)
            end)
        end,
    },
    {
        name = "NAV-002: Cancellation before path starts",
        run = function()
            withTestRig(function(rig)
                local startPosition = rig.root.Position
                local token = CancellationToken.new()
                token.cancel()

                local navigation = rig.startNavigation(createWaypoints({ pointAt(-20, 0) }), token)

                Assert.equal(awaitNavigation(navigation, 2), false, "Path must not be completed")
                Assert.equal(navigation.startedMoves, 0, "Movement must not be started")
                assertStopped(rig, "Humanoid must not move")
                Assert.equal(
                    horizontalDistance(startPosition, rig.root.Position)
                        < STATIONARY_TOLERANCE_STUDS,
                    true,
                    "Humanoid must remain at the start"
                )
            end)
        end,
    },
    {
        name = "NAV-003: Cancellation during path following",
        run = function()
            withTestRig(function(rig)
                local firstWaypoint = pointAt(-30, 0)
                local secondWaypoint = pointAt(10, 0)
                local waypoints = createWaypoints({
                    firstWaypoint,
                    secondWaypoint,
                    pointAt(10, 20),
                })

                local token = CancellationToken.new()
                local navigation = rig.startNavigation(waypoints, token)

                waitUntilWalking(rig, navigation, 2, firstWaypoint)
                Assert.equal(navigation.isDone, false, "Path must still be in progress")

                local positionAtCancellation = rig.root.Position
                token.cancel()

                Assert.equal(awaitNavigation(navigation, 2), false, "Path must not be completed")
                Assert.equal(navigation.moveResults[1], true, "First movement must have succeeded")
                Assert.equal(navigation.moveResults[2], false, "Current movement must be cancelled")

                assertStopped(rig, "Current movement must stop")

                Assert.equal(
                    horizontalDistance(positionAtCancellation, rig.root.Position)
                        < STOPPING_TOLERANCE_STUDS,
                    true,
                    "Humanoid must stop near where it was cancelled"
                )
                Assert.equal(
                    horizontalDistance(rig.root.Position, secondWaypoint) > 10,
                    true,
                    "Humanoid must not finish the cancelled movement"
                )
                Assert.equal(navigation.startedMoves, 2, "Next movement must not be started")
            end)
        end,
    },
    {
        name = "NAV-004: Start new navigation after cancellation",
        run = function()
            withTestRig(function(rig)
                local startPosition = rig.root.Position
                local oldToken = CancellationToken.new()
                local oldNavigation = rig.startNavigation(
                    createWaypoints({ pointAt(20, 0), pointAt(20, 20) }),
                    oldToken
                )

                waitUntilWalking(rig, oldNavigation, 1, startPosition)
                oldToken.cancel()

                Assert.equal(
                    awaitNavigation(oldNavigation, 2),
                    false,
                    "Old path must not be completed"
                )

                local newToken = CancellationToken.new()

                Assert.equal(newToken.isCancellationRequested(), false, "New token must be active")

                local newNavigation = rig.startNavigation(
                    createWaypoints({ pointAt(-30, -10), pointAt(-20, -10) }),
                    newToken
                )

                Assert.equal(awaitNavigation(newNavigation, 12), true, "New path must be completed")
                assertVisitedAll(newNavigation, 2)
                Assert.equal(oldToken.isCancellationRequested(), true, "Old token stays cancelled")
                Assert.equal(oldNavigation.startedMoves, 1, "Old path must not resume")
            end)
        end,
    },
}
