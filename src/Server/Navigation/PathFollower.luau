--!strict

local WaypointCursor = require(script.Parent.WaypointCursor)
local PathFollower = {}

function PathFollower.followWaypoints(
    waypoints: { PathWaypoint },
    moveToWaypoint: (PathWaypoint) -> boolean
): boolean
    local cursor = WaypointCursor.new(waypoints)
    local currentWaypoint = cursor:getCurrentWaypoint()

    while currentWaypoint do
        local success = moveToWaypoint(currentWaypoint)

        if not success then
            return false
        end

        cursor.advance()
        currentWaypoint = cursor:getCurrentWaypoint()
    end

    return true
end

return PathFollower
