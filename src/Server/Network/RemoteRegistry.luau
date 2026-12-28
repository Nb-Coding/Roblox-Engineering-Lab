--!strict

local RemoteRegistry = {}
local RequestValidator = require(script.Parent.RequestValidator)

local MAX_REMOTE_NAME_BYTES = 64

function RemoteRegistry.new(container: Folder)
    local function getOrCreateEvent(eventName: string): RemoteEvent
        if
            not RequestValidator.isNonEmptyString(eventName, MAX_REMOTE_NAME_BYTES)
            or string.match(eventName, "^[A-Za-z][A-Za-z0-9_]*$") == nil
        then
            error("Invalid remote name:" .. tostring(eventName))
        end

        local existingEvent: Instance? = nil

        for _, child in ipairs(container:GetChildren()) do
            if child.Name == eventName then
                if existingEvent then
                    error("Duplicate remote name: " .. eventName)
                end

                existingEvent = child
            end
        end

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
