--!strict

-- Serializes the movements of one actor with a "latest wins" policy: at most one movement
-- runs and at most one request waits. A new request cancels the running movement and
-- replaces the waiting one. Cancellation is cooperative, so the next movement starts only
-- after the running one has returned.
--
-- Contract for callers:
-- * Use one coordinator per Humanoid and move that Humanoid only through it. Exclusivity
--   cannot be guaranteed if anything else operates the Humanoid directly.
-- * A movement must poll isCancellationRequested, return soon after it becomes true, and
--   release its own resources before returning. A movement that never returns blocks the
--   coordinator, because threads are never force-cancelled.
-- * A replaced or cancelled request may never run, so a movement must acquire its
--   resources inside the callback.

local CancellationToken = require(script.Parent.Parent.Core.CancellationToken)

local MovementCoordinator = {}

type RunMovement = (isCancellationRequested: () -> boolean) -> ()

function MovementCoordinator.new()
    local pendingMovement: RunMovement? = nil
    local activeToken: typeof(CancellationToken.new())? = nil
    local isWorkerRunning = false
    local isDestroyed = false

    local function cancelActive(): ()
        if activeToken then
            activeToken.cancel()
        end
    end

    local function runWorker(): ()
        while pendingMovement do
            local movement: RunMovement = pendingMovement
            local token = CancellationToken.new()
            pendingMovement = nil
            activeToken = token

            local succeeded, errorMessage = xpcall(function()
                movement(token.isCancellationRequested)
            end, function(message)
                return debug.traceback(tostring(message))
            end)

            activeToken = nil

            if not succeeded then
                warn("[MovementCoordinator] Movement failed: " .. tostring(errorMessage))
            end

            -- A movement that requests its successor and returns without yielding
            -- would otherwise keep this loop from ever yielding
            if pendingMovement then
                task.wait()
            end
        end

        isWorkerRunning = false
    end

    local function request(runMovement: RunMovement): boolean
        if isDestroyed then
            return false
        end

        pendingMovement = runMovement
        cancelActive()

        if not isWorkerRunning then
            isWorkerRunning = true
            -- Deferred so that the caller never runs the movement itself, and so that
            -- requests made before the worker starts can still replace each other
            task.defer(runWorker)
        end

        return true
    end

    local function cancel(): ()
        pendingMovement = nil
        cancelActive()
    end

    local function isBusy(): boolean
        return activeToken ~= nil or pendingMovement ~= nil
    end

    local function destroy(): ()
        isDestroyed = true
        cancel()
    end

    return {
        request = request,
        cancel = cancel,
        isBusy = isBusy,
        destroy = destroy,
    }
end

return MovementCoordinator
