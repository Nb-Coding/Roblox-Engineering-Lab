--!strict

local RemoteRegistry = {}

function RemoteRegistry.new(container: Folder)
    local function getOrCreateEvent(eventName: string): RemoteEvent
        local existingEvent = container:FindFirstChild(eventName)

        if existingEvent then
            if not existingEvent:IsA("RemoteEvent") then
                error("Remote name collision: " .. eventName)
            end

            return existingEvent
        end

        local newEvent = Instance.new("RemoteEvent")
        newEvent.Name = eventName
        newEvent.Parent = container

        return newEvent
    end

    return {
        getOrCreateEvent = getOrCreateEvent,
    }
end

return RemoteRegistry
