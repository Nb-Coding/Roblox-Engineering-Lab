--!strict

local ServerScriptService = game:GetService("ServerScriptService")
local LineOfSight = require(ServerScriptService.EngineeringLab.Spatial.LineOfSight)

local Assert = require(script.Parent.Parent.helpers.Assert)

local testOrigin = Vector3.new(1000, 1000, 1000)
local testTargetPosition = testOrigin + Vector3.new(10, 0, 0)

local function withTestWall(wallPosition: Vector3, runTest: (BasePart) -> ()): ()
    local wall = Instance.new("Part")
    wall.Name = "LineOfSightTestWall"
    wall.Size = Vector3.new(1, 10, 10)
    wall.Position = wallPosition
    wall.Anchored = true
    wall.CanCollide = true
    wall.CanQuery = true
    wall.Parent = workspace

    local success, testError = pcall(function()
        runTest(wall)
        return nil
    end)

    wall:Destroy()

    if not success then
        error(tostring(testError), 0)
    end
end

return {
    {
        name = "LOS-001: Clear line of sight",
        run = function()
            Assert.equal(
                LineOfSight.hasClearLineOfSight(testOrigin, testTargetPosition, {}),
                true,
                "Unobstructed target must be visible"
            )
        end,
    },
    {
        name = "LOS-002: Obstructed line of sight",
        run = function()
            local wallPosition = testOrigin + Vector3.new(5, 0, 0)

            withTestWall(wallPosition, function(_wall)
                Assert.equal(
                    LineOfSight.hasClearLineOfSight(testOrigin, testTargetPosition, {}),
                    false,
                    "Wall must block line of sight"
                )
            end)
        end,
    },
    {
        name = "LOS-003: Excluded obstacle",
        run = function()
            local wallPosition = testOrigin + Vector3.new(5, 0, 0)

            withTestWall(wallPosition, function(wall)
                Assert.equal(
                    LineOfSight.hasClearLineOfSight(testOrigin, testTargetPosition, { wall }),
                    true,
                    "Excluded wall must not block sight"
                )
            end)
        end,
    },
    {
        name = "LOS-004: Obstacle beyond target",
        run = function()
            local wallPosition = testOrigin + Vector3.new(15, 0, 0)

            withTestWall(wallPosition, function(_wall)
                Assert.equal(
                    LineOfSight.hasClearLineOfSight(testOrigin, testTargetPosition, {}),
                    true,
                    "Obstacle beyond target must not block sight"
                )
            end)
        end,
    },
    {
        name = "LOS-005: Identical positions",
        run = function()
            Assert.equal(
                LineOfSight.hasClearLineOfSight(testOrigin, testOrigin, {}),
                true,
                "Identical positions must return true"
            )
        end,
    },
}
