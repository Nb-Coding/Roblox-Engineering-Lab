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

    local function getState(): string
        return machine.getState()
    end

    local function update(
        health: number,
        targetDistance: number?,
        hasLastKnownPosition: boolean?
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
