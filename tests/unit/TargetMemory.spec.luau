--!strict

local ServerScriptService = game:GetService("ServerScriptService")
local TargetMemory = require(ServerScriptService.EngineeringLab.Spatial.TargetMemory)
local Assert = require(script.Parent.Parent.helpers.Assert)

local firstPosition = Vector3.new(10, 0, 20)
local secondPosition = Vector3.new(30, 0, 40)

return {
    {
        name = "MEM-001: Initial empty memory",
        run = function()
            local memory = TargetMemory.new(5)

            Assert.equal(memory.getLastKnownPosition(0), nil, "Initial memory must be empty")
        end,
    },
    {
        name = "MEM-002: Memory expiration",
        run = function()
            local memory = TargetMemory.new(5)

            memory.remember(firstPosition, 10)

            Assert.equal(
                memory.getLastKnownPosition(14.9),
                firstPosition,
                "Memory must remain before expiration"
            )

            Assert.equal(memory.getLastKnownPosition(15), nil, "Memory must expire at the deadline")
        end,
    },
    {
        name = "MEM-003: Refresh memory",
        run = function()
            local memory = TargetMemory.new(5)

            memory.remember(firstPosition, 10)
            memory.remember(secondPosition, 13)

            Assert.equal(
                memory.getLastKnownPosition(16),
                secondPosition,
                "Position and expiration must be updated"
            )

            Assert.equal(memory.getLastKnownPosition(18), nil, "Refreshed memory must expire")
        end,
    },
    {
        name = "MEM-004: Clear memory",
        run = function()
            local memory = TargetMemory.new(5)

            memory.remember(firstPosition, 10)

            Assert.equal(
                memory.getLastKnownPosition(11),
                firstPosition,
                "Position must be remembered"
            )

            memory.clear()

            Assert.equal(memory.getLastKnownPosition(11), nil, "Cleared memory must be empty")
        end,
    },
    {
        name = "MEM-005: Instance independence",
        run = function()
            local memoryA = TargetMemory.new(5)
            local memoryB = TargetMemory.new(5)

            memoryA.remember(firstPosition, 10)

            Assert.equal(
                memoryA.getLastKnownPosition(11),
                firstPosition,
                "Memory A must remember the position"
            )

            Assert.equal(memoryB.getLastKnownPosition(11), nil, "Memory B must remain empty")
        end,
    },
}
