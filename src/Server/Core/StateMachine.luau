--!strict

export type TransitionMap = {
    [string]: { string },
}

local StateMachine = {}

function StateMachine.new(
    initialState: string,
    transitions: TransitionMap
)

  local currentState = initialState

  local function getState(): string
    return currentState
  end

  local function transition(nextState: string): boolean
    local allowedStates = transitions[currentState]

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