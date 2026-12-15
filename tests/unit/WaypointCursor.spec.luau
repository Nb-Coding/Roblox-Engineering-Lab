--!strict

local ServerScriptService = game:GetService("ServerScriptService")

local WaypointCursor = require(ServerScriptService.EngineeringLab.Navigation.WaypointCursor)

local Assert = require(script.Parent.Parent.helpers.Assert)

local function createTestWaypoints(): { PathWaypoint }
    return {
        PathWaypoint.new(Vector3.new(0, 0, 0), Enum.PathWaypointAction.Walk, ""),
        PathWaypoint.new(Vector3.new(5, 0, 0), Enum.PathWaypointAction.Jump, ""),
    }
end

return {
    {
        name = "WPT-001: Initial waypoint",
        run = function()
            local waypoints = createTestWaypoints()
            local cursor = WaypointCursor.new(waypoints)

            Assert.equal(
                cursor.getCurrentWaypoint(),
                waypoints[1],
                "First waypoint must be returned"
            )
        end,
    },
    {
        name = "WPT-002: Advance waypoint",
        run = function()
            local waypoints = createTestWaypoints()
            local cursor = WaypointCursor.new(waypoints)

            cursor.advance()

            Assert.equal(
                cursor.getCurrentWaypoint(),
                waypoints[2],
                "Second waypoint must be returned"
            )
        end,
    },
    {
        name = "WPT-003: Completed path",
        run = function()
            local cursor = WaypointCursor.new(createTestWaypoints())

            cursor.advance()
            cursor.advance()
            cursor.advance()

            Assert.equal(cursor.getCurrentWaypoint(), nil, "Completed path must return nil")
        end,
    },
    {
        name = "WPT-004: Instance independence",
        run = function()
            local waypoints = createTestWaypoints()

            local cursorA = WaypointCursor.new(waypoints)
            local cursorB = WaypointCursor.new(waypoints)

            cursorA.advance()

            Assert.equal(cursorA.getCurrentWaypoint(), waypoints[2], "Cursor A must advance")

            Assert.equal(
                cursorB.getCurrentWaypoint(),
                waypoints[1],
                "Cursor B must remain unchanged"
            )
        end,
    },
    {
        name = "WPT-005: Empty path",
        run = function()
            local cursor = WaypointCursor.new({})

            cursor.advance()

            Assert.equal(cursor.getCurrentWaypoint(), nil, "Empty path must return nil")
        end,
    },
    {
        name = "WPT-006: Defensive copy",
        run = function()
            local waypoints = createTestWaypoints()
            local originalFirstWaypoint = waypoints[1]
            local cursor = WaypointCursor.new(waypoints)

            table.clear(waypoints)

            Assert.equal(
                cursor.getCurrentWaypoint(),
                originalFirstWaypoint,
                "External changes must not affect the cursor"
            )
        end,
    },
    {
        name = "WPT-007: Advance after completion",
        run = function()
            local cursor = WaypointCursor.new(createTestWaypoints())

            cursor.advance()
            cursor.advance()

            for _ = 1, 10 do
                cursor.advance()
            end

            Assert.equal(cursor.getCurrentWaypoint(), nil, "Completed path must remain completed")
        end,
    },
}
