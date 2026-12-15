--!strict

local LineOfSight = {}

function LineOfSight.hasClearLineOfSight(
    origin: Vector3,
    targetPosition: Vector3,
    excludedInstances: { Instance }
): boolean
    local rayDirection = targetPosition - origin

    if rayDirection.Magnitude == 0 then
        return true
    end

    local raycastParams = RaycastParams.new()
    raycastParams.FilterType = Enum.RaycastFilterType.Exclude
    raycastParams.FilterDescendantsInstances = excludedInstances

    local raycastResult = workspace:Raycast(origin, rayDirection, raycastParams)

    return raycastResult == nil
end

return LineOfSight
