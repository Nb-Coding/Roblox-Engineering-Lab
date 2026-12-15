--!strict

local ServerScriptService = game:GetService("ServerScriptService")
local PathFollower = require(ServerScriptService.EngineeringLab.Navigation.PathFollower)
local Assert = require(script.Parent.Parent.helpers.Assert)

local function createTestWaypoints(): { PathWaypoint }
    return {
        PathWaypoint.new(Vector3.new(0, 0, 0), Enum.PathWaypointAction.Walk, ""),
        PathWaypoint.new(Vector3.new(5, 0, 0), Enum.PathWaypointAction.Jump, ""),
        PathWaypoint.new(Vector3.new(10, 0, 0), Enum.PathWaypointAction.Walk, ""),
    }
end

return {
    {
        name = "PFL-001: Follow waypoints in order",
        run = function()
            local waypoints = createTestWaypoints()
            local visitedWaypoints: { PathWaypoint } = {}

            local completed = PathFollower.followWaypoints(waypoints, function(waypoint)
                table.insert(visitedWaypoints, waypoint)
                return true
            end)

            Assert.equal(completed, true, "Path must be completed")

            Assert.equal(#visitedWaypoints, #waypoints, "All waypoints must be visited")

            for index, waypoint in ipairs(waypoints) do
                Assert.equal(visitedWaypoints[index], waypoint, "Waypoint order must be preserved")
            end
        end,
    },
    {
        name = "PFL-002: Stop on movementfailure",
        run = function()
            local waypoints = createTestWaypoints()
            local visitedWaypoints: { PathWaypoint } = {}

            local completed = PathFollower.followWaypoints(waypoints, function(waypoint)
                table.insert(visitedWaypoints, waypoint)

                return waypoint ~= waypoints[2]
            end)

            Assert.equal(completed, false, "Failed movement must stop path following")

            Assert.equal(#visitedWaypoints, 2, "Movement must stop at the failed waypoint")
        end,
    },
    {
        name = "PFL-003: Empty path",
        run = function()
            local movementCallCount = 0
            local completed = PathFollower.followWaypoints({}, function(_waypoint)
                movementCallCount += 1
                return true
            end)

            Assert.equal(completed, true, "Empty path must be completed")
            Assert.equal(movementCallCount, 0, "Movement must not be called")
        end,
    },
}
