--!strict

local ServerScriptService = game:GetService("ServerScriptService")
local StateMachine = require(
  ServerScriptService.EngineeringLab.Core.StateMachine
)

return function()
  local transitions = {
    Idle = {"Chase"},
    Chase = {"Idle", "Attack"},
    Attack = {"Chase"},
  }

  local machine = StateMachine.new("Idle",transitions)

  -- FSM-001: Initial state should be "Idle"
  assert(
    machine.getState() == "Idle",
    "FSM-001: Initial state must be Idle"
  )

  print("[PASS] FSM-001: Initial state")

  -- FSM-002: Valid transition from Idle to Chase
  local result = machine.transition("Chase")
  assert(
    result == true,
    "FSM-002: Valid transition must succeed"
  )

  assert(
    machine.getState() == "Chase",
    "FSM-002: Current state must be Chase"
  )

  print("[PASS] FSM-002: Valid transition")
end