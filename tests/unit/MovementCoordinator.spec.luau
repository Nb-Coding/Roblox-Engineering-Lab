--!strict

local LogService = game:GetService("LogService")
local ServerScriptService = game:GetService("ServerScriptService")

local MovementCoordinator =
    require(ServerScriptService.EngineeringLab.Navigation.MovementCoordinator)

local Assert = require(script.Parent.Parent.helpers.Assert)

local WAIT_LIMIT_SECONDS = 2
-- Frames given to the coordinator to do something it must not do
local SETTLE_FRAMES = 5

type Coordinator = typeof(MovementCoordinator.new())

-- Records the execution order and the number of movements running at once
type Recorder = {
    events: { string },
    running: number,
    maxRunning: number,
}

-- A movement that stays active until the test releases it, even after being cancelled,
-- so that the test controls how long its cleanup takes.
type Movement = {
    run: (isCancellationRequested: () -> boolean) -> (),
    started: boolean,
    finished: boolean,
    released: boolean,
    isCancellationRequested: () -> boolean,
}

type Context = {
    recorder: Recorder,
    newCoordinator: () -> Coordinator,
    newMovement: (name: string) -> Movement,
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

local function waitUntilIdle(coordinator: Coordinator): ()
    waitUntil(function()
        return not coordinator.isBusy()
    end, "the coordinator to become idle")
end

local function waitUntilStarted(movement: Movement): ()
    waitUntil(function()
        return movement.started
    end, "a movement to start")
end

local function assertEvents(recorder: Recorder, expected: string): ()
    Assert.equal(table.concat(recorder.events, ", "), expected, "Unexpected execution order")
end

local function withContext(runTest: (Context) -> ()): ()
    local recorder: Recorder = { events = {}, running = 0, maxRunning = 0 }
    local coordinators: { Coordinator } = {}
    local movements: { Movement } = {}

    local function newCoordinator(): Coordinator
        local coordinator = MovementCoordinator.new()
        table.insert(coordinators, coordinator)
        return coordinator
    end

    local function newMovement(name: string): Movement
        local movement = {
            started = false,
            finished = false,
            released = false,
            isCancellationRequested = function()
                return false
            end,
        } :: Movement

        movement.run = function(isCancellationRequested)
            movement.isCancellationRequested = isCancellationRequested
            movement.started = true
            recorder.running += 1
            recorder.maxRunning = math.max(recorder.maxRunning, recorder.running)
            table.insert(recorder.events, "start " .. name)

            while not movement.released do
                task.wait()
            end

            table.insert(recorder.events, "end " .. name)
            recorder.running -= 1
            movement.finished = true
        end

        table.insert(movements, movement)
        return movement
    end

    local success, testError = pcall(function()
        runTest({
            recorder = recorder,
            newCoordinator = newCoordinator,
            newMovement = newMovement,
        })
        return nil
    end)

    -- Leave no worker behind, including after a failed assertion
    for _, coordinator in ipairs(coordinators) do
        coordinator.destroy()
    end

    for _, movement in ipairs(movements) do
        movement.released = true
    end

    for _, coordinator in ipairs(coordinators) do
        pcall(waitUntilIdle, coordinator)
    end

    if not success then
        error(tostring(testError), 0)
    end
end

return {
    {
        name = "MCO-001: Normal completion",
        run = function()
            withContext(function(context)
                local coordinator = context.newCoordinator()
                local movement = context.newMovement("A")

                Assert.equal(coordinator.isBusy(), false, "New coordinator must be idle")
                Assert.equal(coordinator.request(movement.run), true, "Request must be accepted")
                Assert.equal(movement.started, false, "Request must not run the movement itself")
                Assert.equal(coordinator.isBusy(), true, "Waiting movement must count as busy")

                waitUntilStarted(movement)
                Assert.equal(movement.isCancellationRequested(), false, "Must not be cancelled")
                Assert.equal(coordinator.isBusy(), true, "Running movement must count as busy")

                movement.released = true
                waitUntilIdle(coordinator)
                assertEvents(context.recorder, "start A, end A")
            end)
        end,
    },
    {
        name = "MCO-002: Replace active movement",
        run = function()
            withContext(function(context)
                local coordinator = context.newCoordinator()
                local first = context.newMovement("A")
                local second = context.newMovement("B")

                coordinator.request(first.run)
                waitUntilStarted(first)

                Assert.equal(coordinator.request(second.run), true, "Request must be accepted")
                Assert.equal(first.isCancellationRequested(), true, "A must be cancelled")

                -- A has not finished its cleanup yet
                settle()
                Assert.equal(second.started, false, "B must wait for A to end")
                Assert.equal(coordinator.isBusy(), true, "Waiting for A must count as busy")

                first.released = true
                waitUntilStarted(second)
                Assert.equal(second.isCancellationRequested(), false, "B must have a new token")

                second.released = true
                waitUntilIdle(coordinator)
                assertEvents(context.recorder, "start A, end A, start B, end B")
                Assert.equal(context.recorder.maxRunning, 1, "Movements must not overlap")
            end)
        end,
    },
    {
        name = "MCO-003: Latest pending request wins",
        run = function()
            withContext(function(context)
                local coordinator = context.newCoordinator()
                local first = context.newMovement("A")
                local second = context.newMovement("B")
                local third = context.newMovement("C")

                coordinator.request(first.run)
                waitUntilStarted(first)
                coordinator.request(second.run)
                coordinator.request(third.run)

                first.released = true
                waitUntilStarted(third)
                third.released = true
                waitUntilIdle(coordinator)

                assertEvents(context.recorder, "start A, end A, start C, end C")
                Assert.equal(context.recorder.maxRunning, 1, "Movements must not overlap")
            end)
        end,
    },
    {
        name = "MCO-004: Replace request before worker starts",
        run = function()
            withContext(function(context)
                local coordinator = context.newCoordinator()
                local first = context.newMovement("A")
                local second = context.newMovement("B")

                coordinator.request(first.run)
                coordinator.request(second.run)

                waitUntilStarted(second)
                -- A second worker would have had time to start something else
                settle()
                second.released = true
                waitUntilIdle(coordinator)

                assertEvents(context.recorder, "start B, end B")
            end)
        end,
    },
    {
        name = "MCO-005: Cancel active and pending requests",
        run = function()
            withContext(function(context)
                local coordinator = context.newCoordinator()
                local first = context.newMovement("A")
                local second = context.newMovement("B")

                coordinator.request(first.run)
                waitUntilStarted(first)
                coordinator.request(second.run)

                coordinator.cancel()
                coordinator.cancel()

                Assert.equal(first.isCancellationRequested(), true, "A must be cancelled")
                Assert.equal(coordinator.isBusy(), true, "A has not ended yet")

                first.released = true
                waitUntilIdle(coordinator)
                settle()

                assertEvents(context.recorder, "start A, end A")
            end)
        end,
    },
    {
        name = "MCO-006: Restart after cancellation",
        run = function()
            withContext(function(context)
                local coordinator = context.newCoordinator()
                local cancelledEarly = context.newMovement("A")
                local second = context.newMovement("B")
                local third = context.newMovement("C")

                -- Cancelled before the worker ran
                coordinator.request(cancelledEarly.run)
                coordinator.cancel()
                Assert.equal(coordinator.isBusy(), false, "Nothing is left to run")

                -- Cancelled while running
                coordinator.request(second.run)
                waitUntilStarted(second)
                coordinator.cancel()

                Assert.equal(coordinator.request(third.run), true, "Request must be accepted")
                second.released = true
                waitUntilStarted(third)
                Assert.equal(third.isCancellationRequested(), false, "C must have a new token")

                third.released = true
                waitUntilIdle(coordinator)

                assertEvents(context.recorder, "start B, end B, start C, end C")
                Assert.equal(context.recorder.maxRunning, 1, "Movements must not overlap")
            end)
        end,
    },
    {
        name = "MCO-007: Instance independence",
        run = function()
            withContext(function(context)
                local coordinatorA = context.newCoordinator()
                local coordinatorB = context.newCoordinator()
                local movementA = context.newMovement("A")
                local movementB = context.newMovement("B")

                coordinatorA.request(movementA.run)
                coordinatorB.request(movementB.run)
                waitUntilStarted(movementA)
                waitUntilStarted(movementB)

                Assert.equal(context.recorder.maxRunning, 2, "Instances must run independently")

                coordinatorA.cancel()

                Assert.equal(movementA.isCancellationRequested(), true, "A must be cancelled")
                Assert.equal(movementB.isCancellationRequested(), false, "B must stay active")

                movementA.released = true
                waitUntilIdle(coordinatorA)
                Assert.equal(coordinatorB.isBusy(), true, "B must still be busy")
            end)
        end,
    },
    {
        name = "MCO-008: Recover from movement exception",
        run = function()
            withContext(function(context)
                local coordinator = context.newCoordinator()
                local following = context.newMovement("B")
                local later = context.newMovement("C")
                local marker = "Intentional MCO-008 failure"
                local isLogged = false

                local connection = LogService.MessageOut:Connect(function(message, messageType)
                    if
                        messageType == Enum.MessageType.MessageWarning
                        and string.find(message, "[MovementCoordinator]", 1, true)
                        and string.find(message, marker, 1, true)
                    then
                        isLogged = true
                    end
                end)

                local success, testError = pcall(function()
                    coordinator.request(function(_isCancellationRequested)
                        coordinator.request(following.run)
                        error(marker)
                    end)

                    waitUntilStarted(following)
                    waitUntil(function()
                        return isLogged
                    end, "the exception to be logged")

                    following.released = true
                    waitUntilIdle(coordinator)

                    Assert.equal(coordinator.request(later.run), true, "Must accept new requests")
                    waitUntilStarted(later)
                    later.released = true
                    waitUntilIdle(coordinator)

                    assertEvents(context.recorder, "start B, end B, start C, end C")
                    return nil
                end)

                connection:Disconnect()

                if not success then
                    error(tostring(testError), 0)
                end
            end)
        end,
    },
    {
        name = "MCO-009: Destroy and reject future requests",
        run = function()
            withContext(function(context)
                local coordinator = context.newCoordinator()
                local first = context.newMovement("A")
                local second = context.newMovement("B")
                local third = context.newMovement("C")

                coordinator.request(first.run)
                waitUntilStarted(first)
                coordinator.request(second.run)

                coordinator.destroy()
                coordinator.destroy()
                coordinator.cancel()

                Assert.equal(first.isCancellationRequested(), true, "A must be cancelled")
                Assert.equal(coordinator.request(third.run), false, "Request must be rejected")
                Assert.equal(coordinator.isBusy(), true, "A has not ended yet")

                first.released = true
                waitUntilIdle(coordinator)
                settle()

                Assert.equal(coordinator.request(third.run), false, "Request must stay rejected")
                assertEvents(context.recorder, "start A, end A")
            end)
        end,
    },
    {
        name = "MCO-010: Reentrant movement request",
        run = function()
            withContext(function(context)
                local coordinator = context.newCoordinator()
                local nested = context.newMovement("B")
                local events = context.recorder.events
                local wasAccepted = false
                local wasCancelled = false

                coordinator.request(function(isCancellationRequested)
                    table.insert(events, "start A")
                    wasAccepted = coordinator.request(nested.run)
                    wasCancelled = isCancellationRequested()
                    settle()
                    table.insert(events, "end A")
                end)

                waitUntilStarted(nested)
                nested.released = true
                waitUntilIdle(coordinator)

                Assert.equal(wasAccepted, true, "Reentrant request must be accepted")
                Assert.equal(wasCancelled, true, "Requesting movement must be cancelled")
                assertEvents(context.recorder, "start A, end A, start B, end B")

                -- A movement that keeps requesting itself must not freeze the thread
                local repeatCount = 0

                local function repeatMovement(_isCancellationRequested: () -> boolean): ()
                    repeatCount += 1

                    if repeatCount < 200 then
                        coordinator.request(repeatMovement)
                    end
                end

                coordinator.request(repeatMovement)
                waitUntil(function()
                    return repeatCount >= 3
                end, "repeated movements")

                Assert.equal(repeatCount < 200, true, "Each repeat must yield between movements")
                coordinator.cancel()
                waitUntilIdle(coordinator)
            end)
        end,
    },
}
