--!strict

local ServerScriptService = game:GetService("ServerScriptService")

local RemoteEventBinding = require(ServerScriptService.EngineeringLab.Network.RemoteEventBinding)

local Assert = require(script.Parent.Parent.helpers.Assert)

local function createConfig()
    return {
        capacity = 2,
        refillPerSecond = 1,
        getTime = function()
            return 0
        end,
        validatePayload = function(_payload: unknown)
            return true
        end,
        executeRequest = function(_userId: number, _payload: unknown) end,
    }
end

return {
    {
        name = "RBD-001: Bind and destroy",
        run = function()
            local remoteEvent = Instance.new("RemoteEvent")

            local binding = RemoteEventBinding.bind(remoteEvent, createConfig())

            local wasBound = binding.isBound()

            binding.destroy()

            local isStillBound = binding.isBound()

            remoteEvent:Destroy()

            Assert.equal(wasBound, true, "Remote must be bound")
            Assert.equal(isStillBound, false, "Remote must be disconnected")
        end,
    },
    {
        name = "RBD-002: Reject duplicate binding",
        run = function()
            local remoteEvent = Instance.new("RemoteEvent")
            local binding = RemoteEventBinding.bind(remoteEvent, createConfig())

            local success, errorMessage = pcall(function()
                local duplicate = RemoteEventBinding.bind(remoteEvent, createConfig())

                duplicate.destroy()
                return nil
            end)

            binding.destroy()
            remoteEvent:Destroy()

            Assert.equal(success, false, "Duplicate binding must be rejected")
            Assert.contains(
                tostring(errorMessage),
                "Remote already bound",
                "Error must explain the duplicate"
            )
        end,
    },
    {
        name = "RBD-003: Rebind after destroy",
        run = function()
            local remoteEvent = Instance.new("RemoteEvent")

            local first = RemoteEventBinding.bind(remoteEvent, createConfig())

            first.destroy()

            local second = RemoteEventBinding.bind(remoteEvent, createConfig())

            first.destroy()

            local isRebound = second.isBound()

            second.destroy()
            remoteEvent:Destroy()

            Assert.equal(isRebound, true, "Remote must be rebound")
        end,
    },
}
