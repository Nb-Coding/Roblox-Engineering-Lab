--!strict

local RequestValidator = {}

function RequestValidator.isFiniteNumber(value: unknown): boolean
    if type(value) ~= "number" then
        return false
    end

    return value > -math.huge and value < math.huge
end

function RequestValidator.isNumberInRange(value: unknown, minimum: number, maximum: number): boolean
    if type(value) ~= "number" then
        return false
    end

    if
        not RequestValidator.isFiniteNumber(value)
        or not RequestValidator.isFiniteNumber(minimum)
        or not RequestValidator.isFiniteNumber(maximum)
    then
        return false
    end

    if minimum > maximum then
        return false
    end

    return value >= minimum and value <= maximum
end

function RequestValidator.isNonEmptyString(value: unknown, maxBytes: number): boolean
    if type(value) ~= "string" then
        return false
    end

    if not RequestValidator.isFiniteNumber(maxBytes) then
        return false
    end

    if maxBytes <= 0 or maxBytes % 1 ~= 0 then
        return false
    end

    local byteLength = #value

    return byteLength >= 1 and byteLength <= maxBytes
end

function RequestValidator.isFiniteVector3(value: unknown): boolean
    if typeof(value) ~= "Vector3" then
        return false
    end

    return RequestValidator.isFiniteNumber(value.X)
        and RequestValidator.isFiniteNumber(value.Y)
        and RequestValidator.isFiniteNumber(value.Z)
end

return RequestValidator
