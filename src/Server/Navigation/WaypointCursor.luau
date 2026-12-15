--!strict

local WaypointCursor = {}

function WaypointCursor.new(waypoints: { PathWaypoint })
    local pathWaypoints = table.clone(waypoints)
    local currentWaypointIndex = 1
    local function getCurrentWaypoint(): PathWaypoint?
        return pathWaypoints[currentWaypointIndex]
    end

    local function advance(): ()
        if currentWaypointIndex <= #pathWaypoints then
            currentWaypointIndex += 1
        end
    end

    return {
        getCurrentWaypoint = getCurrentWaypoint,
        advance = advance,
    }
end

return WaypointCursor
