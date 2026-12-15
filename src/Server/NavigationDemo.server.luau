--!strict

local RunService = game:GetService("RunService")
local PathPlanner = require(script.Parent.Navigation.PathPlanner)
local PathFollower = require(script.Parent.Navigation.PathFollower)
local HumanoidMovement = require(script.Parent.Navigation.HumanoidMovement)

if not RunService:IsStudio() then
    return
end

local enemy = workspace:FindFirstChild("NavigationTestEnemy")
local goal = workspace:FindFirstChild("NavigationGoal")

if not enemy or not enemy:IsA("Model") then
    return
end

if not goal or not goal:IsA("BasePart") then
    return
end

local humanoid = enemy:FindFirstChildOfClass("Humanoid")
local root = enemy:FindFirstChild("HumanoidRootPart")

if not humanoid or not root or not root:IsA("BasePart") then
    error("Invalid navigation test enemy")
end

local landingDeadline = time() + 5

while humanoid.FloorMaterial == Enum.Material.Air do
    if time() >= landingDeadline then
        warn("[Navigation] Enemy is not grounded")
        return
    end

    task.wait()
end

local path, failureReason = PathPlanner.computePath(root.Position, goal.Position)

if not path then
    warn("[Navigation] " .. (failureReason or "Unknown failure"))
    return
end

local waypoints = path:GetWaypoints()
path:Destroy()

print("[Navigation] Waypoints:", #waypoints)

local completed = PathFollower.followWaypoints(waypoints, function(waypoint)
    return HumanoidMovement.moveToWaypoint(humanoid, waypoint)
end)

print("[Navigation] Completed:", completed)
