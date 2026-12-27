--!strict

local TargetMemory = {}

-- NaN fails every comparison, so both checks reject it
local function isPositiveFinite(value: number): boolean
    return value > 0 and value < math.huge
end

local function isNonNegativeFinite(value: number): boolean
    return value >= 0 and value < math.huge
end

function TargetMemory.new(memoryDurationSeconds: number)
    if not isPositiveFinite(memoryDurationSeconds) then
        error("Invalid memory duration: must be positive and finite")
    end

    local lastKnownPosition: Vector3? = nil
    local memoryExpiresAt: number? = nil

    local function remember(position: Vector3, observedAt: number): ()
        if not isNonNegativeFinite(observedAt) then
            error("Invalid observation time: must be non-negative and finite")
        end

        local expiresAt = observedAt + memoryDurationSeconds

        if not isNonNegativeFinite(expiresAt) then
            error("Invalid expiration time: observation time plus duration must be finite")
        end

        lastKnownPosition = position
        memoryExpiresAt = expiresAt
    end

    local function clear(): ()
        lastKnownPosition = nil
        memoryExpiresAt = nil
    end

    local function getLastKnownPosition(now: number): Vector3?
        if not isNonNegativeFinite(now) then
            error("Invalid current time: must be non-negative and finite")
        end

        if memoryExpiresAt == nil then
            return nil
        end

        if now >= memoryExpiresAt then
            clear()
            return nil
        end

        return lastKnownPosition
    end

    return {
        remember = remember,
        getLastKnownPosition = getLastKnownPosition,
        clear = clear,
    }
end

return TargetMemory
