--!strict

local ServerScriptService = game:GetService("ServerScriptService")
local PathPlanner = require(ServerScriptService.EngineeringLab.Navigation.PathPlanner)
local Assert = require(script.Parent.Parent.helpers.Assert)
local testAreaCenter = Vector3.new(1000, 100, 1000)
local function withTestNavigationArea(includeWall: boolean, runTest: (Vector3, Vector3) -> ()): ()
    local testArea = Instance.new("Folder")
    testArea.Name = "NavigationTestArea"

    local floor = Instance.new("Part")
    floor.Name = "TestFloor"
    floor.Size = Vector3.new(100, 2, 80)
    floor.Position = testAreaCenter
    floor.Anchored = true
    floor.Parent = testArea
    if includeWall then
        local wall = Instance.new("Part")
        wall.Name = "TestWall"
        wall.Size = Vector3.new(4, 24, 20)
        wall.Position = testAreaCenter + Vector3.new(0, 13, 0)
        wall.Anchored = true
        wall.Parent = testArea
    end

    testArea.Parent = workspace

    local startPosition = testAreaCenter + Vector3.new(-20, 4, 0)
    local destinationPosition = testAreaCenter + Vector3.new(20, 4, 0)

    local success, testError = pcall(function()
        task.wait()
        runTest(startPosition, destinationPosition)
        return nil
    end)

    testArea:Destroy()

    if not success then
        error(tostring(testError), 0)
    end
end

return {
    {
        name = "PTH-001: Compute valid path",
        run = function()
            withTestNavigationArea(false, function(startPosition, destinationPosition)
                local path, failureReason =
                    PathPlanner.computePath(startPosition, destinationPosition)

                if not path then
                    error(failureReason or "Path must exist")
                end

                local waypoints = path:GetWaypoints()
                path:Destroy()

                Assert.equal(#waypoints > 0, true, "Valid path must contain waypoints")
            end)
        end,
    },
    {
        name = "PTH-002: Navigate around obstacle",
        run = function()
            withTestNavigationArea(true, function(startPosition, destinationPosition)
                local path, failureReason =
                    PathPlanner.computePath(startPosition, destinationPosition)

                if not path then
                    error(failureReason or "Detour path must exist")
                end

                local waypoints = path:GetWaypoints()
                path:Destroy()

                local hasDetourWaypoint = false

                for _, waypoint in ipairs(waypoints) do
                    local lateralOffset = math.abs(waypoint.Position.Z - testAreaCenter.Z)

                    if lateralOffset > 10 then
                        hasDetourWaypoint = true
                        break
                    end
                end

                Assert.equal(hasDetourWaypoint, true, "Path must navigate around the wall")
            end)
        end,
    },
    {
        name = "PTH-003: Handle path computation failure",
        run = function()
            local startPosition = testAreaCenter
            local destinationPosition = startPosition + Vector3.new(4000, 0, 0)

            local path, failureReason = PathPlanner.computePath(startPosition, destinationPosition)

            if path then
                path:Destroy()
            end

            Assert.equal(path == nil, true, "Path must not exist")

            Assert.equal(failureReason ~= nil, true, "Failure reason must be returned")
        end,
    },
}
