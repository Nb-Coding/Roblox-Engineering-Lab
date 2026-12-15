--!strict

local PathfindingService = game:GetService("PathfindingService")
local PathPlanner = {}

function PathPlanner.computePath(
    startPosition: Vector3,
    destinationPosition: Vector3
): (Path?, string?)
    local path = PathfindingService:CreatePath()

    local computeSucceeded, computeError = pcall(function()
        path:ComputeAsync(startPosition, destinationPosition)
        return nil
    end)

    if not computeSucceeded then
        path:Destroy()
        return nil, tostring(computeError)
    end

    if path.Status ~= Enum.PathStatus.Success then
        local failureReason = path.Status.Name
        path:Destroy()
        return nil, failureReason
    end

    return path, nil
end

return PathPlanner
