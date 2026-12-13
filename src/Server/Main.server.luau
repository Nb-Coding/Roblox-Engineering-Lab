--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.EngineeringLab.Config)

print(string.format(
  "[Server] %s v%s initialized",
  Config.ProjectName,
  Config.Version
))