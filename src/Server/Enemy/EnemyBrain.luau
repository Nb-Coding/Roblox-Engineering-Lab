--!strict

local StateMachine = require(script.Parent.Parent.Core.StateMachine)
local EnemyConfig = require(script.Parent.EnemyConfig)

local EnemyBrain = {}

local transitions: StateMachine.TransitionMap = {
    Idle = { "Chase", "Attack", "Dead" },
    Chase = { "Idle", "Attack", "Dead" },
    Attack = { "Idle", "Chase", "Dead" },
    Dead = {},
}

function EnemyBrain.new()
    local machine = StateMachine.new("Idle", transitions)

    local function getState(): string
        return machine.getState()
    end

    local function update(health: number, targetDistance: number?): string
        if machine.getState() == "Dead" then
            return "Dead"
        end

        -- Determine the next state
        if health <= 0 then
            machine.transition("Dead")
        elseif not targetDistance or targetDistance > EnemyConfig.DetectionRange then
            machine.transition("Idle")
        elseif targetDistance <= EnemyConfig.AttackRange then
            machine.transition("Attack")
        else
            machine.transition("Chase")
        end

        return machine.getState()
    end

    return {
        getState = getState,
        update = update,
    }
end

return EnemyBrain
