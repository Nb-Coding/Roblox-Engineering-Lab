--!strict

-- Matches the engine's own MoveTo timeout
local MOVE_TIMEOUT_SECONDS = 8

local HumanoidMovement = {}

local function canMove(humanoid: Humanoid): boolean
    return humanoid.Health > 0 and humanoid:IsDescendantOf(workspace)
end

local function stopMoving(humanoid: Humanoid): ()
    humanoid.Jump = false

    local rootPart = humanoid.RootPart

    -- Humanoid:Move(Vector3.zero) does not cancel an active MoveTo, so the goal is
    -- replaced with the current position instead.
    if rootPart and canMove(humanoid) then
        humanoid:MoveTo(rootPart.Position)
    end
end

-- Moves the humanoid to the waypoint and yields until the movement ends.
-- Returns true only when the waypoint is reached. Cancellation, death, removal from
-- the Workspace and timeout return false, and cancellation wins over arrival.
--
-- The caller owns the humanoid's movement until this function returns: it must not
-- start another movement on the same humanoid in the meantime.
--
-- isCancellationRequested is polled once per frame and must not yield.
function HumanoidMovement.moveToWaypoint(
    humanoid: Humanoid,
    waypoint: PathWaypoint,
    isCancellationRequested: (() -> boolean)?
): boolean
    local function shouldCancel(): boolean
        return isCancellationRequested ~= nil and isCancellationRequested()
    end

    if shouldCancel() or not canMove(humanoid) then
        return false
    end

    local moveResult: boolean? = nil

    -- Connected before MoveTo so that the completion event cannot be missed
    local connection = humanoid.MoveToFinished:Connect(function(reached)
        moveResult = reached
    end)

    local function waitForArrival(): boolean
        if waypoint.Action == Enum.PathWaypointAction.Jump then
            humanoid.Jump = true
        end

        humanoid:MoveTo(waypoint.Position)

        local deadline = time() + MOVE_TIMEOUT_SECONDS

        while not shouldCancel() and canMove(humanoid) do
            if moveResult ~= nil then
                return moveResult
            end

            if time() >= deadline then
                break
            end

            task.wait()
        end

        return false
    end

    -- pcall keeps the connection from leaking if the callback or the engine throws
    local completed, outcome = pcall(waitForArrival)

    connection:Disconnect()

    local reachedWaypoint = completed and outcome == true

    if not reachedWaypoint then
        stopMoving(humanoid)
    end

    if not completed then
        error(outcome, 0)
    end

    return reachedWaypoint
end

return HumanoidMovement
