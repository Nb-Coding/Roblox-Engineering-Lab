--!strict

-- Turns frequent destination updates into path computations and coordinated movements.
--
-- Paths are computed apart from the movement: the current movement continues until the
-- next path is ready. A newer destination does not cancel a computation in progress,
-- it waits for it (only the latest one is kept). Otherwise a target that keeps moving
-- during slow computations would prevent every movement from starting.
-- Only stop and destroy discard a computation.
--
-- The session owns the movement of its actor: nothing else may move it.

local CancellationToken = require(script.Parent.Parent.Core.CancellationToken)
local HumanoidMovement = require(script.Parent.HumanoidMovement)
local MovementCoordinator = require(script.Parent.MovementCoordinator)
local PathFollower = require(script.Parent.PathFollower)
local PathPlanner = require(script.Parent.PathPlanner)

local DEFAULT_REPLAN_INTERVAL_SECONDS = 0.5
local DEFAULT_REPLAN_DISTANCE_STUDS = 4
local DEFAULT_RETRY_INTERVAL_SECONDS = 1

local NavigationSession = {}

export type Status = "Idle" | "Planning" | "Moving" | "Reached" | "Failed"

export type Dependencies = {
    -- May yield. Returns nil and a reason when there is no path.
    computeWaypoints: (start: Vector3, destination: Vector3) -> ({ PathWaypoint }?, string?),
    getPosition: () -> Vector3,
    -- Yields until the movement ends and must honor cancellation
    moveToWaypoint: (
        waypoint: PathWaypoint,
        isCancellationRequested: () -> boolean
    ) -> boolean,
    getTime: () -> number,
}

export type Config = {
    replanIntervalSeconds: number?,
    replanDistanceStuds: number?,
    retryIntervalSeconds: number?,
}

type Request = {
    id: number,
    destination: Vector3,
}

local function isPositiveFinite(value: number): boolean
    return value > 0 and value < math.huge
end

local function isNonNegativeFinite(value: number): boolean
    return value >= 0 and value < math.huge
end

local function isFiniteVector(vector: Vector3): boolean
    return isNonNegativeFinite(math.abs(vector.X))
        and isNonNegativeFinite(math.abs(vector.Y))
        and isNonNegativeFinite(math.abs(vector.Z))
end

-- Connects a session to PathPlanner and HumanoidMovement
function NavigationSession.createHumanoidDependencies(humanoid: Humanoid): Dependencies
    return {
        computeWaypoints = function(start, destination)
            local path, failureReason = PathPlanner.computePath(start, destination)

            if not path then
                return nil, failureReason
            end

            -- The Path is not needed once its waypoints have been copied
            local waypoints = path:GetWaypoints()
            path:Destroy()

            -- The first waypoint is the start, which a moving actor has already left
            if #waypoints > 1 then
                table.remove(waypoints, 1)
            end

            return waypoints, nil
        end,
        getPosition = function()
            local rootPart = humanoid.RootPart

            if not rootPart then
                error("Humanoid has no root part")
            end

            return rootPart.Position
        end,
        moveToWaypoint = function(waypoint, isCancellationRequested)
            return HumanoidMovement.moveToWaypoint(humanoid, waypoint, isCancellationRequested)
        end,
        getTime = time,
    }
end

function NavigationSession.new(dependencies: Dependencies, config: Config?)
    local settings: Config = config or {}
    local replanInterval = settings.replanIntervalSeconds or DEFAULT_REPLAN_INTERVAL_SECONDS
    local replanDistance = settings.replanDistanceStuds or DEFAULT_REPLAN_DISTANCE_STUDS
    local retryInterval = settings.retryIntervalSeconds or DEFAULT_RETRY_INTERVAL_SECONDS

    if not isNonNegativeFinite(replanInterval) then
        error("Invalid replan interval: must be non-negative and finite")
    end

    if not isPositiveFinite(replanDistance) then
        error("Invalid replan distance: must be positive and finite")
    end

    if not isPositiveFinite(retryInterval) then
        error("Invalid retry interval: must be positive and finite")
    end

    local coordinator = MovementCoordinator.new()
    local status: Status = "Idle"
    local failureReason: string? = nil
    local failedAt = 0
    local acceptedDestination: Vector3? = nil
    local acceptedAt = 0
    -- Results of any request other than the latest one must not change the state
    local latestRequestId = 0
    local pendingRequest: Request? = nil
    local plannerToken: typeof(CancellationToken.new())? = nil
    local isDestroyed = false

    local function markFailed(reason: string): ()
        status = "Failed"
        failureReason = reason
        failedAt = dependencies.getTime()
    end

    local function follow(waypoints: { PathWaypoint }, requestId: number): ()
        if requestId == latestRequestId then
            status = "Moving"
        end

        coordinator.request(function(isCancellationRequested)
            local completed = false

            local succeeded, errorMessage = pcall(function()
                completed = PathFollower.followWaypoints(waypoints, function(waypoint)
                    return dependencies.moveToWaypoint(waypoint, isCancellationRequested)
                end, isCancellationRequested)
            end)

            if not isCancellationRequested() and requestId == latestRequestId then
                if completed then
                    status = "Reached"
                else
                    markFailed("MovementFailed")
                end
            end

            -- Rethrown so that the coordinator logs it
            if not succeeded then
                error(errorMessage, 0)
            end
        end)
    end

    local function computeSafely(destination: Vector3): ({ PathWaypoint }?, string?)
        local waypoints: { PathWaypoint }? = nil
        local reason: string? = nil

        local succeeded, errorMessage = pcall(function()
            waypoints, reason =
                dependencies.computeWaypoints(dependencies.getPosition(), destination)
        end)

        if not succeeded then
            warn("[NavigationSession] Path computation failed: " .. tostring(errorMessage))
            return nil, tostring(errorMessage)
        end

        return waypoints, reason
    end

    local function runPlanner(token: typeof(CancellationToken.new())): ()
        while not token.isCancellationRequested() and pendingRequest do
            local request: Request = pendingRequest
            pendingRequest = nil

            local waypoints, reason = computeSafely(request.destination)

            -- Stopped while computing: the path is stale and a new planner may exist
            if token.isCancellationRequested() then
                return
            end

            if waypoints then
                follow(waypoints, request.id)
            elseif request.id == latestRequestId then
                markFailed(reason or "UnknownFailure")
            end
        end

        if plannerToken == token then
            plannerToken = nil
        end
    end

    local function shouldAccept(destination: Vector3, now: number): boolean
        if not acceptedDestination then
            return true
        end

        if status == "Failed" then
            return now - failedAt >= retryInterval
        end

        return (destination - acceptedDestination).Magnitude >= replanDistance
            and now - acceptedAt >= replanInterval
    end

    -- Returns whether the destination was accepted, not whether it can be reached
    local function setDestination(destination: Vector3): boolean
        if not isFiniteVector(destination) then
            error("Invalid destination: components must be finite")
        end

        if isDestroyed then
            return false
        end

        local now = dependencies.getTime()

        if not shouldAccept(destination, now) then
            return false
        end

        latestRequestId += 1
        acceptedDestination = destination
        acceptedAt = now
        status = "Planning"
        failureReason = nil
        pendingRequest = { id = latestRequestId, destination = destination }

        if not plannerToken then
            local token = CancellationToken.new()
            plannerToken = token
            task.defer(runPlanner, token)
        end

        return true
    end

    local function stop(): ()
        if plannerToken then
            plannerToken.cancel()
            plannerToken = nil
        end

        latestRequestId += 1
        pendingRequest = nil
        acceptedDestination = nil
        status = "Idle"
        failureReason = nil
        coordinator.cancel()
    end

    local function destroy(): ()
        isDestroyed = true
        stop()
        coordinator.destroy()
    end

    -- A discarded computation that has not returned yet does not count as busy
    local function isBusy(): boolean
        return plannerToken ~= nil or coordinator.isBusy()
    end

    local function getStatus(): (Status, string?)
        return status, failureReason
    end

    return {
        setDestination = setDestination,
        stop = stop,
        destroy = destroy,
        isBusy = isBusy,
        getStatus = getStatus,
    }
end

return NavigationSession
