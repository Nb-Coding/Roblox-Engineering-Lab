--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

if not RunService:IsStudio() then
    return
end

local remoteFolder =
    ReplicatedStorage.EngineeringLab:WaitForChild("SkillDemoRemotes", 10)

if not remoteFolder then
    return
end

local useSkillEvent = remoteFolder:WaitForChild("UseSkill", 10)

if not useSkillEvent or not useSkillEvent:IsA("RemoteEvent") then
    return
end

UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed then
        return
    end

    if input.KeyCode == Enum.KeyCode.H then
        useSkillEvent:FireServer("Heal")
    end
end)

print("[SkillDemo] Press H to heal")