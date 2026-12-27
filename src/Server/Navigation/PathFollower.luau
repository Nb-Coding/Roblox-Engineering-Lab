--!strict

local WaypointCursor = require(script.Parent.WaypointCursor)
local PathFollower = {}

-- Cancellation is cooperative: it is checked between movements and does not
-- interrupt a moveToWaypoint call that is already running.
function PathFollower.followWaypoints(
    waypoints: { PathWaypoint },
    moveToWaypoint: (PathWaypoint) -> boolean,
    isCancellationRequested: (() -> boolean)?
): boolean
    local function shouldStop(): boolean
        return isCancellationRequested ~= nil and isCancellationRequested()
    end

    -- Checked before the loop so that a cancelled empty path is not reported as completed
    if shouldStop() then
        return false
    end

    local cursor = WaypointCursor.new(waypoints)
    local currentWaypoint = cursor.getCurrentWaypoint()

    while currentWaypoint do
        if shouldStop() then
            return false
        end

        local success = moveToWaypoint(currentWaypoint)

        if not success or shouldStop() then
            return false
        end

        cursor.advance()
        currentWaypoint = cursor.getCurrentWaypoint()
    end

    return true
end

return PathFollower
