--!strict

local AttackCooldown = require(script.Parent.Parent.Combat.AttackCooldown)

local HEAL_AMOUNT = 20
local HEAL_COOLDOWN_SECONDS = 3

type CooldownInstance = {
    tryAttack: (number) -> boolean,
}

export type Dependencies = {
    getHumanoid: (number) -> Humanoid?,
    getTime: () -> number,
}

local SkillService = {}

function SkillService.new(dependencies: Dependencies)
    local cooldowns: { [number]: CooldownInstance? } = {}

    local function getOrCreateCooldown(userId: number): CooldownInstance
        local existingCooldown = cooldowns[userId]

        if existingCooldown then
            return existingCooldown
        end

        local newCooldown = AttackCooldown.new(HEAL_COOLDOWN_SECONDS)

        cooldowns[userId] = newCooldown

        return newCooldown
    end

    local function tryUseSkill(userId: number, skillId: unknown): (boolean, string?)
        if skillId ~= "Heal" then
            return false, "UnknownSkill"
        end

        local humanoid = dependencies.getHumanoid(userId)

        if not humanoid then
            return false, "CharacterUnavailable"
        end

        if humanoid.Health <= 0 then
            return false, "CharacterDead"
        end

        local cooldown = getOrCreateCooldown(userId)

        if not cooldown.tryAttack(dependencies.getTime()) then
            return false, "Cooldown"
        end

        humanoid.Health = math.min(humanoid.Health + HEAL_AMOUNT, humanoid.MaxHealth)

        return true, nil
    end

    local function removePlayer(userId: number): ()
        cooldowns[userId] = nil
    end

    return {
        tryUseSkill = tryUseSkill,
        removePlayer = removePlayer,
    }
end

return SkillService
