--!strict

local TargetMemory = {}

function TargetMemory.new(memoryDurationSeconds: number)
    local lastKnownPosition: Vector3? = nil
    local memoryExpiresAt: number? = nil

    local function remember(position: Vector3, observedAt: number): ()
        lastKnownPosition = position
        memoryExpiresAt = observedAt + memoryDurationSeconds
    end

    local function clear(): ()
        lastKnownPosition = nil
        memoryExpiresAt = nil
    end

    local function getLastKnownPosition(now: number): Vector3?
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
