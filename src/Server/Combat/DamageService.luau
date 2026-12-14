--!strict

local DamageService = {}

local function isPositiveFinite(value: number): boolean
    return value > 0 and value < math.huge
end

function DamageService.applyDamage(targetHumanoid: Humanoid, damageAmount: number): number
    if not isPositiveFinite(damageAmount) then
        error("Damage amount must be positive and finite")
    end

    if targetHumanoid.Health <= 0 then
        return 0
    end

    local targetCharacter = targetHumanoid.Parent

    if targetCharacter and targetCharacter:FindFirstChildOfClass("ForceField") then
        return 0
    end

    local healthBeforeDamage = targetHumanoid.Health

    local cappedDamage = math.min(damageAmount, healthBeforeDamage)

    targetHumanoid:TakeDamage(cappedDamage)

    local appliedDamage = healthBeforeDamage - targetHumanoid.Health

    return math.max(0, appliedDamage)
end

return DamageService
