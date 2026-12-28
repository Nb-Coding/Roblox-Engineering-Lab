--!strict

local ServerScriptService = game:GetService("ServerScriptService")

local RateLimiter = require(ServerScriptService.EngineeringLab.Network.RateLimiter)

local Assert = require(script.Parent.Parent.helpers.Assert)

local NOT_A_NUMBER = 0 / 0

local function assertRejected(action: () -> ...unknown, expectedMessage: string, label: string): ()
    local succeeded, errorMessage = pcall(action)

    Assert.equal(succeeded, false, label .. " must be rejected")
    Assert.contains(tostring(errorMessage), expectedMessage, label .. " must explain the reason")
end

return {
    {
        name = "RLT-001: Initial request",
        run = function()
            local limiter = RateLimiter.new(1, 1)

            Assert.equal(limiter.tryAcquire(100), true, "First request must succeed")
        end,
    },
    {
        name = "RLT-002: Burst capacity",
        run = function()
            local limiter = RateLimiter.new(3, 1)

            for request = 1, 3 do
                Assert.equal(limiter.tryAcquire(10), true, `Burst request {request} must succeed`)
            end
        end,
    },
    {
        name = "RLT-003: Exhausted bucket",
        run = function()
            local limiter = RateLimiter.new(2, 1)

            limiter.tryAcquire(10)
            limiter.tryAcquire(10)

            Assert.equal(limiter.tryAcquire(10), false, "Empty bucket must reject")
        end,
    },
    {
        name = "RLT-004: Partial refill",
        run = function()
            local limiter = RateLimiter.new(1, 2)

            limiter.tryAcquire(0)

            Assert.equal(limiter.tryAcquire(0.25), false, "Half a token is not enough")
            Assert.equal(limiter.tryAcquire(0.5), true, "Partial refills must accumulate")
        end,
    },
    {
        name = "RLT-005: Refill boundary",
        run = function()
            local limiter = RateLimiter.new(1, 2)

            limiter.tryAcquire(10)

            Assert.equal(limiter.tryAcquire(10.499), false, "Just before the boundary")
            Assert.equal(limiter.tryAcquire(10.5), true, "Exactly at the boundary")

            -- 0.3 - 0.2 is slightly less than 0.1 in binary floating point
            local decimalLimiter = RateLimiter.new(1, 10)

            decimalLimiter.tryAcquire(0.2)

            Assert.equal(decimalLimiter.tryAcquire(0.29), false, "Before the decimal boundary")
            Assert.equal(decimalLimiter.tryAcquire(0.3), true, "At the decimal boundary")
        end,
    },
    {
        name = "RLT-006: Capacity limit",
        run = function()
            local limiter = RateLimiter.new(2, 5)

            limiter.tryAcquire(0)
            limiter.tryAcquire(0)

            Assert.equal(limiter.tryAcquire(1000), true, "First request after a long wait")
            Assert.equal(limiter.tryAcquire(1000), true, "Second request after a long wait")
            Assert.equal(limiter.tryAcquire(1000), false, "Refill must stop at the capacity")
        end,
    },
    {
        name = "RLT-007: Rejected request does not consume tokens",
        run = function()
            local limiter = RateLimiter.new(1, 1)

            limiter.tryAcquire(0)

            for step = 1, 9 do
                Assert.equal(limiter.tryAcquire(step / 10), false, "Not refilled yet")
            end

            Assert.equal(limiter.tryAcquire(1), true, "Rejections must not delay the refill")
        end,
    },
    {
        name = "RLT-008: Instance independence",
        run = function()
            local first = RateLimiter.new(1, 1)
            local second = RateLimiter.new(1, 1)

            first.tryAcquire(50)

            Assert.equal(first.tryAcquire(50), false, "First limiter must be empty")
            Assert.equal(second.tryAcquire(10), true, "Second limiter keeps its own state")
        end,
    },
    {
        name = "RLT-009: Invalid capacity",
        run = function()
            for _, capacity in { 0, -1, 1.5, NOT_A_NUMBER, math.huge, -math.huge, 2 ^ 53 } do
                assertRejected(function()
                    RateLimiter.new(capacity, 1)
                end, "Invalid capacity", `Capacity {capacity}`)
            end
        end,
    },
    {
        name = "RLT-010: Invalid refill rate",
        run = function()
            for _, rate in { 0, -1, NOT_A_NUMBER, math.huge, -math.huge } do
                assertRejected(function()
                    RateLimiter.new(1, rate)
                end, "Invalid refill rate", `Refill rate {rate}`)
            end
        end,
    },
    {
        name = "RLT-011: Invalid timestamp",
        run = function()
            local limiter = RateLimiter.new(2, 1)

            limiter.tryAcquire(10)

            for _, now in { -1, NOT_A_NUMBER, math.huge, -math.huge } do
                assertRejected(function()
                    limiter.tryAcquire(now)
                end, "Invalid timestamp", `Timestamp {now}`)
            end

            Assert.equal(limiter.tryAcquire(10), true, "The remaining token must be intact")
            Assert.equal(limiter.tryAcquire(10), false, "No token may be added")

            -- An invalid first timestamp must not become the time reference
            local unused = RateLimiter.new(1, 1)
            pcall(unused.tryAcquire, -1)

            Assert.equal(unused.tryAcquire(0), true, "Zero is a valid first timestamp")
        end,
    },
    {
        name = "RLT-012: Backward timestamp",
        run = function()
            local limiter = RateLimiter.new(2, 1)

            limiter.tryAcquire(10)

            assertRejected(function()
                limiter.tryAcquire(9)
            end, "Backward timestamp", "A time before the last request")

            Assert.equal(limiter.tryAcquire(10), true, "The remaining token must be intact")

            -- A rejected request also moves the latest time forward
            Assert.equal(limiter.tryAcquire(10.5), false, "Bucket is empty")

            assertRejected(function()
                limiter.tryAcquire(10.4)
            end, "Backward timestamp", "A time before a rejected request")

            Assert.equal(limiter.tryAcquire(11), true, "Refill must be unaffected")
        end,
    },
}
