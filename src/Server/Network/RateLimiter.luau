--!strict

-- Token bucket: the bucket starts full, each accepted request takes one token, and tokens
-- come back at a constant rate up to the capacity. Time is passed in by the caller, so
-- nothing runs in the background. All calls on one instance must use the same clock.

-- Binary floating point can leave a refill just short of a whole token, for example
-- (0.3 - 0.2) * 10 is slightly less than 1
local TOKEN_TOLERANCE = 1e-9
local MAX_SAFE_INTEGER = 2 ^ 53 - 1

local RateLimiter = {}

local function isPositiveFinite(value: number): boolean
    return value > 0 and value < math.huge
end

local function isNonNegativeFinite(value: number): boolean
    return value >= 0 and value < math.huge
end

local function isPositiveInteger(value: number): boolean
    return isPositiveFinite(value) and value <= MAX_SAFE_INTEGER and value % 1 == 0
end

function RateLimiter.new(capacity: number, refillPerSecond: number)
    if not isPositiveInteger(capacity) then
        error("Invalid capacity: must be a positive integer")
    end

    if not isPositiveFinite(refillPerSecond) then
        error("Invalid refill rate: must be positive and finite")
    end

    -- The balance right after the last accepted request. Rejections leave both values
    -- untouched, so rounding errors do not pile up while requests are being refused.
    local tokensAtLastAcquire = capacity
    local lastAcquireTime: number? = nil
    local latestRequestTime: number? = nil

    local function countAvailableTokens(now: number): number
        if lastAcquireTime == nil then
            return tokensAtLastAcquire
        end

        local refilledTokens = (now - lastAcquireTime) * refillPerSecond

        return math.min(capacity, tokensAtLastAcquire + refilledTokens)
    end

    local function tryAcquire(now: number): boolean
        if not isNonNegativeFinite(now) then
            error("Invalid timestamp: must be non-negative and finite")
        end

        if latestRequestTime ~= nil and now < latestRequestTime then
            error("Backward timestamp: must not be earlier than the previous request")
        end

        latestRequestTime = now

        local availableTokens = countAvailableTokens(now)

        if availableTokens < 1 - TOKEN_TOLERANCE then
            return false
        end

        tokensAtLastAcquire = availableTokens - 1
        lastAcquireTime = now
        return true
    end

    return {
        tryAcquire = tryAcquire,
    }
end

return RateLimiter
