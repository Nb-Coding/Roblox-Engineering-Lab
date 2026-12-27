--!strict

local ServerScriptService = game:GetService("ServerScriptService")

local NavigationSession = require(ServerScriptService.EngineeringLab.Navigation.NavigationSession)

local Assert = require(script.Parent.Parent.helpers.Assert)

local WAIT_LIMIT_SECONDS = 2
-- Frames given to the session to do something it must not do
local SETTLE_FRAMES = 5

local origin = Vector3.zero
local firstDestination = Vector3.new(20, 0, 0)
local secondDestination = Vector3.new(40, 0, 0)
local thirdDestination = Vector3.new(60, 0, 0)

type Session = typeof(NavigationSession.new(({} :: any) :: NavigationSession.Dependencies))

-- A path computation that yields until the test resolves it
type Computation = {
    start: Vector3,
    destination: Vector3,
    isResolved: boolean,
    hasReturned: boolean,
    failureReason: string?,
    errorMessage: string?,
}

-- A waypoint movement that yields until the test finishes it or it is cancelled
type Move = {
    target: Vector3,
    result: boolean?,
    wasCancelled: boolean,
    hasReturned: boolean,
}

type Context = {
    now: number,
    position: Vector3,
    computations: { Computation },
    moves: { Move },
    maxRunningMoves: number,
    newSession: (config: NavigationSession.Config?) -> Session,
}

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

local function waitForComputation(context: Context, index: number): Computation
    waitUntil(function()
        return context.computations[index] ~= nil
    end, `computation {index}`)

    return context.computations[index]
end

local function waitForMove(context: Context, index: number): Move
    waitUntil(function()
        return context.moves[index] ~= nil
    end, `movement {index}`)

    return context.moves[index]
end

local function resolve(computation: Computation, failureReason: string?): ()
    computation.failureReason = failureReason
    computation.isResolved = true

    waitUntil(function()
        return computation.hasReturned
    end, "a computation to return")
end

local function waitForStatus(session: Session, expected: NavigationSession.Status): ()
    waitUntil(function()
        local status = session.getStatus()
        return status == expected
    end, "status " .. expected)
end

local function assertStatus(session: Session, expected: NavigationSession.Status): ()
    local status = session.getStatus()
    Assert.equal(status, expected, "Unexpected status")
end

-- Completes the computation and the movement for a destination
local function arrive(context: Context, session: Session, computation: number, move: number): ()
    resolve(waitForComputation(context, computation))
    waitForMove(context, move).result = true
    waitForStatus(session, "Reached")
end

local function withContext(runTest: (Context) -> ()): ()
    local sessions: { Session } = {}
    local runningMoves = 0
    local context = {
        now = 0,
        position = origin,
        computations = {},
        moves = {},
        maxRunningMoves = 0,
    } :: Context

    local dependencies: NavigationSession.Dependencies = {
        computeWaypoints = function(start, destination)
            local computation: Computation = {
                start = start,
                destination = destination,
                isResolved = false,
                hasReturned = false,
                failureReason = nil,
                errorMessage = nil,
            }
            table.insert(context.computations, computation)

            while not computation.isResolved do
                task.wait()
            end

            computation.hasReturned = true

            if computation.errorMessage then
                error(computation.errorMessage)
            end

            if computation.failureReason then
                return nil, computation.failureReason
            end

            return { PathWaypoint.new(destination, Enum.PathWaypointAction.Walk, "") }, nil
        end,
        getPosition = function()
            return context.position
        end,
        moveToWaypoint = function(waypoint, isCancellationRequested)
            local move: Move = {
                target = waypoint.Position,
                result = nil,
                wasCancelled = false,
                hasReturned = false,
            }
            table.insert(context.moves, move)
            runningMoves += 1
            context.maxRunningMoves = math.max(context.maxRunningMoves, runningMoves)

            while move.result == nil and not isCancellationRequested() do
                task.wait()
            end

            runningMoves -= 1
            move.wasCancelled = isCancellationRequested()
            move.hasReturned = true

            return not move.wasCancelled and move.result == true
        end,
        getTime = function()
            return context.now
        end,
    }

    context.newSession = function(config: NavigationSession.Config?): Session
        local session = NavigationSession.new(dependencies, config)
        table.insert(sessions, session)
        return session
    end

    local success, testError = pcall(function()
        runTest(context)
        return nil
    end)

    -- Leave no thread waiting, including after a failed assertion
    for _, session in ipairs(sessions) do
        session.destroy()
    end

    for _, computation in ipairs(context.computations) do
        computation.isResolved = true
    end

    for _, move in ipairs(context.moves) do
        move.result = false
    end

    settle()

    if not success then
        error(tostring(testError), 0)
    end
end

return {
    {
        name = "NVS-001: Initial destination",
        run = function()
            withContext(function(context)
                local session = context.newSession()
                context.position = Vector3.new(1, 2, 3)

                assertStatus(session, "Idle")
                Assert.equal(session.setDestination(firstDestination), true, "Must be accepted")
                Assert.equal(#context.computations, 0, "Caller must not compute the path")
                Assert.equal(session.isBusy(), true, "Session must be busy")
                assertStatus(session, "Planning")

                local computation = waitForComputation(context, 1)
                Assert.equal(computation.start, context.position, "Must start from position")
                Assert.equal(computation.destination, firstDestination, "Destination")

                resolve(computation)
                local move = waitForMove(context, 1)
                Assert.equal(move.target, firstDestination, "Must follow the computed path")
                assertStatus(session, "Moving")

                move.result = true
                waitForStatus(session, "Reached")
                waitUntil(function()
                    return not session.isBusy()
                end, "the session to become idle")
            end)
        end,
    },
    {
        name = "NVS-002: Ignore unchanged destination",
        run = function()
            withContext(function(context)
                local session = context.newSession()
                session.setDestination(firstDestination)

                context.now = 10
                Assert.equal(session.setDestination(firstDestination), false, "While planning")

                resolve(waitForComputation(context, 1))
                local move = waitForMove(context, 1)
                Assert.equal(session.setDestination(firstDestination), false, "While moving")

                move.result = true
                waitForStatus(session, "Reached")
                Assert.equal(session.setDestination(firstDestination), false, "After arrival")

                settle()
                Assert.equal(#context.computations, 1, "Path must be computed once")
                Assert.equal(move.wasCancelled, false, "Movement must not be interrupted")
            end)
        end,
    },
    {
        name = "NVS-003: Below movement threshold",
        run = function()
            withContext(function(context)
                local session = context.newSession()
                session.setDestination(origin)

                context.now = 10
                Assert.equal(session.setDestination(Vector3.new(2.5, 0, 0)), false, "2.5 studs")
                Assert.equal(session.setDestination(Vector3.new(3.9, 0, 0)), false, "3.9 studs")
                -- 1.1 studs from the last request, 5 studs from the last accepted one
                Assert.equal(
                    session.setDestination(Vector3.new(5, 0, 0)),
                    true,
                    "Threshold must be measured from the accepted destination"
                )

                context.now = 20
                Assert.equal(
                    session.setDestination(Vector3.new(9, 0, 0)),
                    true,
                    "Exactly 4 studs must be accepted"
                )
            end)
        end,
    },
    {
        name = "NVS-004: Before replan interval",
        run = function()
            withContext(function(context)
                local session = context.newSession()
                session.setDestination(firstDestination)

                context.now = 0.49
                Assert.equal(session.setDestination(secondDestination), false, "Too early")

                context.now = 0.5
                Assert.equal(session.setDestination(secondDestination), true, "Interval elapsed")

                context.now = 0.9
                Assert.equal(
                    session.setDestination(thirdDestination),
                    false,
                    "Interval restarts from the accepted request"
                )
            end)
        end,
    },
    {
        name = "NVS-005: Replan after threshold and interval",
        run = function()
            withContext(function(context)
                local session = context.newSession()
                session.setDestination(firstDestination)
                resolve(waitForComputation(context, 1))
                local firstMove = waitForMove(context, 1)

                context.now = 1
                context.position = Vector3.new(5, 0, 0)
                Assert.equal(session.setDestination(secondDestination), true, "Must be accepted")

                local secondComputation = waitForComputation(context, 2)
                Assert.equal(secondComputation.start, context.position, "Replan from position")
                settle()
                Assert.equal(firstMove.hasReturned, false, "Keep moving while planning")

                -- Requests made during a slow computation must not discard it
                context.now = 2
                Assert.equal(session.setDestination(thirdDestination), true, "Must be accepted")
                context.now = 3
                Assert.equal(session.setDestination(origin), true, "Must be accepted")
                settle()
                Assert.equal(#context.computations, 2, "Only one computation at a time")

                resolve(secondComputation)
                local secondMove = waitForMove(context, 2)
                Assert.equal(firstMove.wasCancelled, true, "Old movement must be cancelled")
                Assert.equal(secondMove.target, secondDestination, "Computed path must be used")

                -- Only the latest of the waiting destinations is computed
                local latestComputation = waitForComputation(context, 3)
                Assert.equal(latestComputation.destination, origin, "Latest destination wins")
                resolve(latestComputation)

                local latestMove = waitForMove(context, 3)
                Assert.equal(latestMove.target, origin, "Latest path must be followed")
                latestMove.result = true
                waitForStatus(session, "Reached")
                Assert.equal(context.maxRunningMoves, 1, "Movements must not overlap")
            end)
        end,
    },
    {
        name = "NVS-006: Discard stale path computation",
        run = function()
            withContext(function(context)
                local session = context.newSession()

                session.setDestination(firstDestination)
                local staleSuccess = waitForComputation(context, 1)
                session.stop()

                session.setDestination(secondDestination)
                local staleFailure = waitForComputation(context, 2)
                session.stop()

                session.setDestination(thirdDestination)
                resolve(waitForComputation(context, 3))
                local move = waitForMove(context, 1)
                Assert.equal(move.target, thirdDestination, "Latest path must be followed")

                -- The old computations finish after the newer one
                resolve(staleSuccess)
                resolve(staleFailure, "NoPath")
                settle()

                Assert.equal(#context.moves, 1, "Stale path must not be followed")
                Assert.equal(move.hasReturned, false, "Current movement must continue")
                assertStatus(session, "Moving")
            end)
        end,
    },
    {
        name = "NVS-007: Retry after path failure",
        run = function()
            withContext(function(context)
                local session = context.newSession()
                session.setDestination(firstDestination)

                context.now = 5
                resolve(waitForComputation(context, 1), "NoPath")
                waitForStatus(session, "Failed")
                local _, reason = session.getStatus()
                Assert.equal(reason, "NoPath", "Failure reason must be kept")

                context.now = 5.9
                Assert.equal(session.setDestination(firstDestination), false, "Too early")
                Assert.equal(session.setDestination(secondDestination), false, "Too early")
                context.now = 6
                Assert.equal(session.setDestination(firstDestination), true, "Retry")

                -- A computation that throws is also a failure
                local throwing = waitForComputation(context, 2)
                throwing.errorMessage = "Intentional NVS-007 failure"
                resolve(throwing)
                waitForStatus(session, "Failed")

                -- A movement that fails is also a failure
                context.now = 7
                Assert.equal(session.setDestination(firstDestination), true, "Retry")
                resolve(waitForComputation(context, 3))
                waitForMove(context, 1).result = false
                waitForStatus(session, "Failed")
                Assert.equal(session.setDestination(firstDestination), false, "Too early")

                context.now = 8
                Assert.equal(session.setDestination(firstDestination), true, "Retry")
                arrive(context, session, 4, 2)
            end)
        end,
    },
    {
        name = "NVS-008: Stop and restart",
        run = function()
            withContext(function(context)
                local session = context.newSession()
                session.setDestination(firstDestination)
                resolve(waitForComputation(context, 1))
                local firstMove = waitForMove(context, 1)

                session.stop()
                session.stop()
                assertStatus(session, "Idle")

                waitUntil(function()
                    return not session.isBusy()
                end, "the movement to stop")
                Assert.equal(firstMove.wasCancelled, true, "Movement must be cancelled")
                assertStatus(session, "Idle")

                Assert.equal(
                    session.setDestination(firstDestination),
                    true,
                    "Same destination must be accepted right after stop"
                )
                arrive(context, session, 2, 2)
            end)
        end,
    },
    {
        name = "NVS-009: Destroy session",
        run = function()
            withContext(function(context)
                local session = context.newSession()
                local other = context.newSession()

                session.setDestination(firstDestination)
                resolve(waitForComputation(context, 1))
                local move = waitForMove(context, 1)

                context.now = 1
                session.setDestination(secondDestination)
                local pending = waitForComputation(context, 2)

                session.destroy()
                session.destroy()
                session.stop()

                Assert.equal(session.setDestination(thirdDestination), false, "Must be rejected")
                resolve(pending)
                settle()

                Assert.equal(move.wasCancelled, true, "Movement must be cancelled")
                Assert.equal(#context.moves, 1, "No movement may start after destroy")
                Assert.equal(session.isBusy(), false, "Destroyed session must be idle")
                assertStatus(session, "Idle")
                Assert.equal(other.setDestination(firstDestination), true, "Independent session")
            end)
        end,
    },
    {
        name = "NVS-010: Invalid configuration and destination",
        run = function()
            withContext(function(context)
                local invalidConfigs: { NavigationSession.Config } = {
                    { replanIntervalSeconds = -1 },
                    { replanIntervalSeconds = math.huge },
                    { replanIntervalSeconds = 0 / 0 },
                    { replanDistanceStuds = 0 },
                    { replanDistanceStuds = -4 },
                    { replanDistanceStuds = 0 / 0 },
                    { retryIntervalSeconds = 0 },
                    { retryIntervalSeconds = math.huge },
                }

                for _, config in ipairs(invalidConfigs) do
                    local success, message = pcall(function()
                        context.newSession(config)
                    end)

                    Assert.equal(success, false, "Invalid config must be rejected")
                    Assert.contains(tostring(message), "Invalid ", "Error must be descriptive")
                end

                local session = context.newSession()

                for _, value in ipairs({ math.huge, -math.huge, 0 / 0 }) do
                    for _, destination in ipairs({
                        Vector3.new(value, 0, 0),
                        Vector3.new(0, value, 0),
                        Vector3.new(0, 0, value),
                    }) do
                        local success, message = pcall(function()
                            session.setDestination(destination)
                        end)

                        Assert.equal(success, false, "Invalid destination must be rejected")
                        Assert.contains(tostring(message), "Invalid destination", "Message")
                    end
                end

                assertStatus(session, "Idle")
                Assert.equal(session.setDestination(firstDestination), true, "Still usable")
            end)
        end,
    },
}
