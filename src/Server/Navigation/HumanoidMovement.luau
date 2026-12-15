--!strict

local HumanoidMovement = {}

function HumanoidMovement.moveToWaypoint(humanoid: Humanoid, waypoint: PathWaypoint): boolean
    if humanoid.Health <= 0 then
        return false
    end

    if waypoint.Action == Enum.PathWaypointAction.Jump then
        humanoid.Jump = true
    end

    humanoid:MoveTo(waypoint.Position)

    local reachedWaypoint = humanoid.MoveToFinished:Wait()

    return reachedWaypoint and humanoid.Health > 0
end

return HumanoidMovement
