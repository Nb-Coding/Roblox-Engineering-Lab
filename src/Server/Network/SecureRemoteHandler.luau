--!strict

local RateLimiter = require(script.Parent.RateLimiter)

export type Config = {
    capacity: number,
    refillPerSecond: number,
    getTime: () -> number,
    validatePayload: (unknown) -> boolean,
    executeRequest: (number, unknown) -> (),
}

type RateLimiterInstance = {
    tryAcquire: (number) -> boolean,
}

local SecureRemoteHandler = {}

function SecureRemoteHandler.new(config: Config)
    local limiters: { [number]: RateLimiterInstance? } = {}

    local function getOrCreateLimiter(userId: number): RateLimiterInstance
        local existingLimiter = limiters[userId]

        if existingLimiter then
            return existingLimiter
        end

        local newLimiter = RateLimiter.new(config.capacity, config.refillPerSecond)

        limiters[userId] = newLimiter

        return newLimiter
    end

    local function handleRequest(userId: number, ...: unknown): (boolean, string?)
        local limiter = getOrCreateLimiter(userId)

        if not limiter.tryAcquire(config.getTime()) then
            return false, "RateLimited"
        end

        if select("#", ...) ~= 1 then
            return false, "InvalidPayload"
        end

        local payload = ...

        local validationSucceeded, payloadIsValid = pcall(function()
            return config.validatePayload(payload)
        end)

        if not validationSucceeded then
            return false, "ValidationError"
        end

        if payloadIsValid ~= true then
            return false, "InvalidPayload"
        end

        local executionSucceeded = pcall(function()
            config.executeRequest(userId, payload)
            return nil
        end)

        if not executionSucceeded then
            return false, "ExecutionError"
        end

        return true, nil
    end

    local function removePlayer(userId: number): ()
        limiters[userId] = nil
    end

    return {
        handleRequest = handleRequest,
        removePlayer = removePlayer,
    }
end

return SecureRemoteHandler
