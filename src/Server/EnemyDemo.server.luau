--!strict

local RunService = game:GetService("RunService")

if not RunService:IsStudio() then
    return
end

local EnemyController = require(script.Parent.Enemy.EnemyController)

local enemy = workspace:FindFirstChild("TestEnemy")

if not enemy or not enemy:IsA("Model") then
    warn("[EnemyDemo] TestEnemy model not found")
    return
end

EnemyController.run(enemy)
