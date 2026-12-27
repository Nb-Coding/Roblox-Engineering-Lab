--!strict

local CancellationToken = {}

function CancellationToken.new()
    local cancellationRequested = false

    local function cancel(): ()
        cancellationRequested = true
    end

    local function isCancellationRequested(): boolean
        return cancellationRequested
    end

    return {
        cancel = cancel,
        isCancellationRequested = isCancellationRequested,
    }
end

return CancellationToken
