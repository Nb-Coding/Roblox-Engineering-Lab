--!strict

local ReplicatedStorage = game: GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.EngineeringLab.Config)

print(string.format(
  "[Client] %s v%s initialized",
  Config.ProjectName,
  Config.Version
))