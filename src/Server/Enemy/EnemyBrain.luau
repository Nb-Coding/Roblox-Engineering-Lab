--!strict

local StateMachine = require(script.Parent.Parent.Core.StateMachine)
local EnemyConfig = require(script.Parent.EnemyConfig)

local EnemyBrain = {}

local transitions: StateMachine.TransitionMap = {
    Idle = { "Chase", "Attack", "Search", "Dead" },
    Chase = { "Idle", "Attack", "Search", "Dead" },
    Attack = { "Idle", "Chase", "Search", "Dead" },
    Search = { "Idle", "Chase", "Attack", "Dead" },
    Dead = {},
}

function EnemyBrain.new()
    local machine = StateMachine.new("Idle", transitions)

    -- Whether the current target has been in attack range during this Attack
    local isEngaged = false
    local outOfRangeSince: number? = nil

    -- Call when the target changes, so that it does not inherit the grace period
    local function resetAttackGrace(): ()
        isEngaged = false
        outOfRangeSince = nil
    end

    local function isAttackHeld(targetDistance: number, now: number?): boolean
        if not isEngaged or not now or targetDistance > EnemyConfig.AttackExitRange then
            return false
        end

        local since = outOfRangeSince or now
        outOfRangeSince = since

        return now - since < EnemyConfig.AttackExitGraceSeconds
    end

    local function getState(): string
        return machine.getState()
    end

    local function update(
        health: number,
        targetDistance: number?,
        hasLastKnownPosition: boolean?,
        now: number?
    ): string
        if machine.getState() == "Dead" then
            return "Dead"
        end

        -- Determine the next state
        if health <= 0 then
            machine.transition("Dead")
        elseif not targetDistance or targetDistance > EnemyConfig.DetectionRange then
            if hasLastKnownPosition then
                machine.transition("Search")
            else
                machine.transition("Idle")
            end
        elseif targetDistance <= EnemyConfig.AttackRange then
            machine.transition("Attack")
            isEngaged = true
            outOfRangeSince = nil
        elseif not isAttackHeld(targetDistance, now) then
            machine.transition("Chase")
        end

        if machine.getState() ~= "Attack" then
            resetAttackGrace()
        end

        return machine.getState()
    end

    return {
        getState = getState,
        update = update,
        resetAttackGrace = resetAttackGrace,
    }
end

return EnemyBrain
