## State Machine Design Decisions

### Closure-based Encapsulation

- Decision: Use closures to maintain private instance state.
- Reason: Prevent direct external modification of currentState.
- Trade-off: Functions are created for each instance.

### Fail Fast Validation

- Decision: Validate transition definitions during construction.
- Reason: Detect invalid configurations before gameplay.

### Defensive Copy

- Decision: Clone the transition map and its nested arrays.
- Reason: Prevent external mutations from invalidating internal rules.
- Trade-off: Additional allocation during construction.

### Strict Typing

- Decision: Use Luau strict mode and explicit type definitions.
- Reason: Detect type-related problems during development.

### Separation of Responsibilities

- Decision: Extract validation and copying into private functions.
- Reason: Improve readability and maintainability.

### Test-Driven Development

- Decision: Apply the Red-Green-Refactor development cycle.
- Reason: Verify behavior before and after implementation changes.

### Test Isolation

- Decision: Execute individual test cases independently using pcall.
- Reason: Continue testing even when an individual case fails.

### Reusable Test Infrastructure

- Decision: Implement Assert.equal, Assert.contains, and TestRunner.
- Reason: Standardize assertions, diagnostics, and result aggregation.

### Current Limitations

- Tests run inside Roblox Studio.
- CI integration is planned but not implemented.
- Test timeouts and asynchronous test support are not implemented.
- Performance benchmarking has not yet been conducted.
