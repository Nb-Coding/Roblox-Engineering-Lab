--!strict

local AttackCooldown = {}

local function isNonNegativeFinite(value: number): boolean
    return value >= 0 and value < math.huge
end

function AttackCooldown.new(cooldown: number)
    if not isNonNegativeFinite(cooldown) then
        error("Invalid cooldown")
    end

    local lastAttackTime: number? = nil

    local function tryAttack(now: number): boolean
        if not isNonNegativeFinite(now) then
            error("Invalid timestamp")
        end

        if lastAttackTime ~= nil and now < lastAttackTime + cooldown then
            return false
        end

        lastAttackTime = now
        return true
    end

    return {
        tryAttack = tryAttack,
    }
end

return AttackCooldown
