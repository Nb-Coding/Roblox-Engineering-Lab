--!strict

local ServerScriptService = game:GetService("ServerScriptService")
local TargetMemory = require(ServerScriptService.EngineeringLab.Spatial.TargetMemory)
local Assert = require(script.Parent.Parent.helpers.Assert)

local firstPosition = Vector3.new(10, 0, 20)
local secondPosition = Vector3.new(30, 0, 40)

local invalidTimes = { -1, math.huge, -math.huge, 0 / 0 }

local function assertRejected(action: () -> ...any, expectedMessage: string): ()
    local success, errorMessage = pcall(action)

    Assert.equal(success, false, "Invalid input must be rejected")
    Assert.contains(tostring(errorMessage), expectedMessage, "Error must describe the input")
end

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
    {
        name = "MEM-006: Invalid memory duration",
        run = function()
            for _, duration in ipairs({ 0, -1, math.huge, -math.huge, 0 / 0 }) do
                assertRejected(function()
                    TargetMemory.new(duration)
                end, "Invalid memory duration")
            end
        end,
    },
    {
        name = "MEM-007: Invalid observation time",
        run = function()
            local memory = TargetMemory.new(5)
            memory.remember(firstPosition, 10)

            for _, observedAt in ipairs(invalidTimes) do
                assertRejected(function()
                    memory.remember(secondPosition, observedAt)
                end, "Invalid observation time")

                Assert.equal(
                    memory.getLastKnownPosition(11),
                    firstPosition,
                    "Existing memory must be preserved"
                )
            end

            Assert.equal(memory.getLastKnownPosition(15), nil, "Expiration must be unchanged")
        end,
    },
    {
        name = "MEM-008: Invalid current time",
        run = function()
            local memory = TargetMemory.new(5)

            -- Rejected even while there is nothing to expire
            assertRejected(function()
                memory.getLastKnownPosition(-1)
            end, "Invalid current time")

            memory.remember(firstPosition, 10)

            for _, now in ipairs(invalidTimes) do
                assertRejected(function()
                    memory.getLastKnownPosition(now)
                end, "Invalid current time")

                Assert.equal(
                    memory.getLastKnownPosition(11),
                    firstPosition,
                    "Existing memory must be preserved"
                )
            end
        end,
    },
    {
        name = "MEM-009: Time zero is valid",
        run = function()
            local memory = TargetMemory.new(5)

            memory.remember(firstPosition, 0)

            Assert.equal(
                memory.getLastKnownPosition(0),
                firstPosition,
                "Position observed at time zero must be remembered"
            )
            Assert.equal(memory.getLastKnownPosition(5), nil, "Memory must expire at the deadline")
        end,
    },
    {
        name = "MEM-010: Expiration overflow",
        run = function()
            local memory = TargetMemory.new(1e308)
            memory.remember(firstPosition, 0)

            -- Both values are finite, but their sum is infinite
            assertRejected(function()
                memory.remember(secondPosition, 1e308)
            end, "Invalid expiration time")

            Assert.equal(
                memory.getLastKnownPosition(11),
                firstPosition,
                "Existing memory must be preserved"
            )
        end,
    },
}
