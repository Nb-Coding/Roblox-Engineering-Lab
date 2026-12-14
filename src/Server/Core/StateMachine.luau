--!strict

export type TransitionMap = {
    [string]: { string },
}

local StateMachine = {}

-- constructor for the StateMachine
function StateMachine.new(initialState: string, transitions: TransitionMap)
    -- FSM-008
    if transitions[initialState] == nil then
        error("Invalid initial state: Unknown" .. initialState)
    end

    -- FSM-010
    for state, allowedStates in pairs(transitions) do
        if state == "" then
            error("Empty state name")
        end

        for _, targetState in ipairs(allowedStates) do
            if transitions[targetState] == nil then
                error(string.format("Undefined transition target %s -> %s ", state, targetState))
            end
        end
    end

    -- FSM-011
    local copiedTransitions: TransitionMap = {}

    for state, allowedStates in pairs(transitions) do
        copiedTransitions[state] = table.clone(allowedStates)
    end

    local currentState = initialState

    local function getState(): string
        return currentState
    end

    local function transition(nextState: string): boolean
        if nextState == currentState then
            return false
        end

        local allowedStates = copiedTransitions[currentState]

        if table.find(allowedStates, nextState) ~= nil then
            currentState = nextState
            return true
        end

        return false
    end

    return {
        getState = getState,
        transition = transition,
    }
end

return StateMachine
