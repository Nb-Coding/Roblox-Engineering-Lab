--!strict

local ServerScriptService = game:GetService("ServerScriptService")
local StateMachine = require(ServerScriptService.EngineeringLab.Core.StateMachine)

return function()
    local transitions = {
        Idle = { "Chase" },
        Chase = { "Idle", "Attack" },
        Attack = { "Chase" },
    }

    local machine = StateMachine.new("Idle", transitions)

    -- FSM-001: Initial state should be "Idle"
    assert(machine.getState() == "Idle", "FSM-001: Initial state must be Idle")

    print("[PASS] FSM-001: Initial state")

    -- FSM-002: Valid transition from Idle to Chase
    local result = machine.transition("Chase")
    assert(result == true, "FSM-002: Valid transition must succeed")

    assert(machine.getState() == "Chase", "FSM-002: Current state must be Chase")

    print("[PASS] FSM-002: Valid transition")

    -- FSM-003: Invalid transition
    local invalidMachine = StateMachine.new("Idle", transitions)

    assert(
        invalidMachine.transition("Attack") == false,
        "FSM-003: Invalid transition must be rejected"
    )

    print("[PASS] FSM-003: Invalid transition")

    -- FSM-004: State preservation
    assert(invalidMachine.getState() == "Idle", "FSM-004: State must remain Idle")

    print("[PASS] FSM-004: State preservation")

    -- FSM-005: Same state transition
    local sameStateMachine = StateMachine.new("Idle", transitions)

    assert(
        sameStateMachine.transition("Idle") == false,
        "FSM-005: Same state transition must be rejected"
    )

    assert(sameStateMachine.getState() == "Idle", "FSM-005: State must remain Idle")

    print("[PASS] FSM-005: Same state transition")

    --FSM-006: Instance independence
    local machineA = StateMachine.new("Idle", transitions)
    local machineB = StateMachine.new("Idle", transitions)

    assert(machineA.transition("Chase") == true, "FSM-006: Machine A transition must succeed")

    assert(machineA.getState() == "Chase", "FSM-006: Machine A must be Chase")

    assert(machineB.getState() == "Idle", "FSM-006: Machine B must remain Idle")

    print("[PASS] FSM-006: Instance independence")

    -- FSM-007: Unknown state rejection
    local unknownMachine = StateMachine.new("Idle", transitions)

    assert(unknownMachine.transition("Unknown") == false, "FSM-007: Unknown state must be rejected")

    assert(unknownMachine.getState() == "Idle", "FSM-007: State must remain Idle")

    print("[PASS] FSM-007: Unknown state rejection")

    -- FSM-008: Invalid initial state
    local success, errorMessage = pcall(function()
        StateMachine.new("Unknown", transitions)
    end)

    assert(success == false, "FSM-008: Invalid initial state must raise an error")

    assert(
        string.find(tostring(errorMessage), "Invalid initial state", 1, true) ~= nil,
        "FSM-008: Error must describe the invalid initial state"
    )

    print("[PASS] FSM-008: Invalid initial state")

    --FSM-009: Explicit self-transition rejection
    local selfTransitions = {
        Idle = { "Idle", "Chase" },
        Chase = { "Idle" },
    }

    local selfMachine = StateMachine.new("Idle", selfTransitions)

    assert(
        selfMachine.transition("Idle") == false,
        "FSM-009: Explicit self-transition must be rejected"
    )

    assert(selfMachine.getState() == "Idle", "FSM-009: State must remain Idle")

    print("[PASS] FSM-009: Explicit self-transition rejection")

    -- FSM-010: Undefined transition target
    local invalidTransitions = {
        Idle = { "Chase", "Flying" },
        Chase = { "Idle" },
    }

    local invalidTargetSuccess, invalidTargetError = pcall(function()
        StateMachine.new("Idle", invalidTransitions)
    end)

    assert(
        invalidTargetSuccess == false,
        "FSM-010: Undefined transition target must raise an error"
    )

    assert(
        string.find(tostring(invalidTargetError), "Undefined transition target", 1, true) ~= nil,
        "FSM-010: Error must describe the undefined transition target"
    )

    print("[PASS] FSM-010: Undefined transition target")

    -- FSM-011: External mutation protection
    local mutableTransitions = {
        Idle = { "Chase" },
        Chase = { "Idle" },
    }

    local protectedMachine = StateMachine.new("Idle", mutableTransitions)

    --Modify the original transition table
    table.insert(mutableTransitions.Idle, "Flying")

    assert(
        protectedMachine.transition("Flying") == false,
        "FSM-011: External mutation must not affect transitions"
    )

    assert(protectedMachine.getState() == "Idle", "FSM-011: State must remain Idle")

    assert(
        protectedMachine.transition("Chase") == true,
        "FSM-011: Original valid transition must still succeed"
    )

    print("[PASS] FSM-011: External mutation protection")

    -- FSM-012: Empty state name rejection
    local emptyStateTransitions = {
        [""] = { "Idle" },
        Idle = { "" },
    }

    local emptyStateSuccess, emptyStateError = pcall(function()
        StateMachine.new("Idle", emptyStateTransitions)
    end)

    assert(emptyStateSuccess == false, "FSM-012: Empty state name must be rejected")

    assert(
        string.find(tostring(emptyStateError), "Empty state name", 1, true) ~= nil,
        "FSM-012: Error must describe the empty state name"
    )

    print("[PASS] FSM-012: Empty state name rejection")

    --FSM-013: Terminal state
    local terminalTransitions = {
        Idle = { "Chase", "Dead" },
        Chase = { "Idle", "Attack", "Dead" },
        Attack = { "Chase", "Dead" },
        Dead = {},
    }

    local terminalMachine = StateMachine.new("Idle", terminalTransitions)

    assert(
        -- Idle -> Dead
        terminalMachine.transition("Dead") == true,
        "FSM-013: Transition to Dead must succeed"
    )

    assert(
        -- State should now be Dead
        terminalMachine.getState() == "Dead",
        "FSM-013: Current state must be Dead"
    )

    assert(
        -- Dead -> Idle should be rejected
        terminalMachine.transition("Idle") == false,
        "FSM-013: Terminal state must reject transitions"
    )

    assert(
        -- State should still be Dead
        terminalMachine.getState() == "Dead",
        "FSM-013: State must remain Dead"
    )

    print("[PASS] FSM-013: Terminal state")

    -- FSM-014: Empty transition map

    local emptyTransitions: StateMachine.TransitionMap = {}

    local emptyTransitionSuccess, emptyTransitionError = pcall(function()
        StateMachine.new("Idle", emptyTransitions)
    end)

    assert(emptyTransitionSuccess == false, "FSM-014: Empty transition map must raise an error")

    assert(
        string.find(tostring(emptyTransitionError), "Invalid initial state", 1, true) ~= nil,
        "FSM-014: Error must describe the invalid initial state"
    )

    print("[PASS] FSM-014: Empty transition map")
end
