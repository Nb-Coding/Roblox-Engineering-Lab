--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

if not RunService:IsStudio() then
    return
end

local RemoteRegistry = require(script.Parent.Network.RemoteRegistry)
local RemoteEventBinding = require(script.Parent.Network.RemoteEventBinding)
local RequestValidator = require(script.Parent.Network.RequestValidator)
local SkillService = require(script.Parent.Skill.SkillService)

local function getHumanoid(userId: number): Humanoid?
    local player = Players:GetPlayerByUserId(userId)

    if not player or not player.Character then
        return nil
    end

    return player.Character:FindFirstChildOfClass("Humanoid")
end

local skillService = SkillService.new({
    getHumanoid = getHumanoid,
    getTime = time,
})

local remoteFolder = Instance.new("Folder")
remoteFolder.Name = "SkillDemoRemotes"

local registry = RemoteRegistry.new(remoteFolder)
local useSkillEvent = registry.getOrCreateEvent("UseSkill")

local binding = RemoteEventBinding.bind(useSkillEvent, {
    capacity = 2,
    refillPerSecond = 1,
    getTime = time,

    validatePayload = function(payload)
        return RequestValidator.isNonEmptyString(payload, 32)
    end,

    -- executeRequest = function(userId, payload)
    --     local success, reason =
    --         skillService.tryUseSkill(userId, payload)

    --     print(
    --         "[SkillDemo]",
    --         userId,
    --         if success then "Accepted" else reason
    --     )
    -- end,

    executeRequest = function(userId, payload)
        local humanoid = getHumanoid(userId)
        local healthBefore = if humanoid then humanoid.Health else nil

        local success, reason = skillService.tryUseSkill(userId, payload)

        local healthAfter = if humanoid then humanoid.Health else nil

        print(
            "[SkillDemo]",
            if success then "Accepted" else reason,
            "HP:",
            healthBefore,
            "->",
            healthAfter
        )
    end,
})

local removingConnection = Players.PlayerRemoving:Connect(function(player)
    skillService.removePlayer(player.UserId)
end)

remoteFolder.Destroying:Connect(function()
    binding.destroy()
    removingConnection:Disconnect()
end)

remoteFolder.Parent = ReplicatedStorage.EngineeringLab

print("[SkillDemo] Server ready")
