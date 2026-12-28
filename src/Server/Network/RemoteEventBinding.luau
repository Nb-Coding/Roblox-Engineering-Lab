--!strict

local Players = game:GetService("Players")

local SecureRemoteHandler = require(script.Parent.SecureRemoteHandler)

local RemoteEventBinding = {}

local activeBindings: { [RemoteEvent]: boolean? } = {}

function RemoteEventBinding.bind(remoteEvent: RemoteEvent, config: SecureRemoteHandler.Config)
    if activeBindings[remoteEvent] then
        error("Remote already bound: " .. remoteEvent.Name)
    end

    local handler = SecureRemoteHandler.new(config)
    local active = true

    activeBindings[remoteEvent] = true

    local requestConnection = remoteEvent.OnServerEvent:Connect(
        function(player: Player, ...: unknown)
            if not active or player.Parent ~= Players then
                return
            end

            handler.handleRequest(player.UserId, ...)
        end
    )

    local removingConnection = Players.PlayerRemoving:Connect(function(player: Player)
        if active then
            handler.removePlayer(player.UserId)
        end
    end)

    local destroyingConnection: RBXScriptConnection? = nil

    local function isBound(): boolean
        return active and requestConnection.Connected
    end

    local function destroy(): ()
        if not active then
            return
        end

        active = false

        requestConnection:Disconnect()
        removingConnection:Disconnect()

        if destroyingConnection then
            destroyingConnection:Disconnect()
        end

        activeBindings[remoteEvent] = nil
    end

    destroyingConnection = remoteEvent.Destroying:Connect(destroy)

    return {
        isBound = isBound,
        destroy = destroy,
    }
end

return RemoteEventBinding
