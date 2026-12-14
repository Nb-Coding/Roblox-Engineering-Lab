## API Reference

### StateMachine.new(initialState, transitions)

Creates an independent state machine instance.

| Parameter    | Type          | Description               |
| ------------ | ------------- | ------------------------- |
| initialState | string        | Initial state name        |
| transitions  | TransitionMap | Allowed state transitions |

### getState(): string

Returns the current state.

### transition(nextState: string): boolean

Attempts to transition to the specified state.

- Returns true when the transition succeeds.
- Returns false when the transition is rejected.
- Rejected transitions preserve the current state.

## Validation Rules

- The initial state must exist.
- Empty state names are rejected.
- All transition targets must be defined.
- Self-transitions are rejected.
- Terminal states are supported.
- External modifications must not affect internal transitions.

## Usage Example

```luau
local machine = StateMachine.new("Idle", {
    Idle = { "Chase" },
    Chase = { "Idle", "Attack" },
    Attack = { "Chase", "Dead" },
    Dead = {},
})

machine.transition("Chase")
print(machine.getState()) -- Chase
```

## Unit Test Results

| ID      | Test Case                          | Result |
| ------- | ---------------------------------- | ------ |
| FSM-001 | Initial state                      | PASS   |
| FSM-002 | Valid transition                   | PASS   |
| FSM-003 | Invalid transition                 | PASS   |
| FSM-004 | State preservation                 | PASS   |
| FSM-005 | Same state transition              | PASS   |
| FSM-006 | Instance independence              | PASS   |
| FSM-007 | Unknown state rejection            | PASS   |
| FSM-008 | Invalid initial state              | PASS   |
| FSM-009 | Explicit self-transition rejection | PASS   |
| FSM-010 | Undefined transition target        | PASS   |
| FSM-011 | External mutation protection       | PASS   |
| FSM-012 | Empty state name rejection         | PASS   |
| FSM-013 | Terminal state                     | PASS   |
| FSM-014 | Empty transition map               | PASS   |

Verified: 2026-12-14

Total: 14 / Passed: 14 / Failed: 0
