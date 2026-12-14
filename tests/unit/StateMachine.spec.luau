--!strict

local ServerScriptService = game:GetService("ServerScriptService")
local StateMachine = require(ServerScriptService.EngineeringLab.Core.StateMachine)
local Assert = require(script.Parent.Parent.helpers.Assert)

export type TestCase = {
    name: string,
    run: () -> (),
}

local function createTransitions(): StateMachine.TransitionMap
    return {
        Idle = { "Chase" },
        Chase = { "Idle", "Attack" },
        Attack = { "Chase" },
    }
end

local tests: { TestCase } = {
    {
        name = "FSM-001: Initial state",
        run = function()
            local machine = StateMachine.new("Idle", createTransitions())

            Assert.equal(machine.getState(), "Idle", "Initial state must be Idle")
        end,
    },
    {
        name = "FSM-002: Valid transition",
        run = function()
            local machine = StateMachine.new("Idle", createTransitions())

            Assert.equal(machine.transition("Chase"), true, "Valid transition must succeed")

            Assert.equal(machine.getState(), "Chase", "Current state must be Chase")
        end,
    },
    {
        name = "FSM-003: Invalid transition",
        run = function()
            local machine = StateMachine.new("Idle", createTransitions())

            Assert.equal(machine.transition("Attack"), false, "Invalid transition must be rejected")
        end,
    },
    {
        name = "FSM-004: State preservation",
        run = function()
            local machine = StateMachine.new("Idle", createTransitions())

            Assert.equal(machine.transition("Attack"), false, "Invalid transition must be rejected")

            Assert.equal(machine.getState(), "Idle", "State must remain Idle")
        end,
    },
    {
        name = "FSM-005: Same state transition",
        run = function()
            local machine = StateMachine.new("Idle", createTransitions())

            Assert.equal(
                machine.transition("Idle"),
                false,
                "Same state transition must be rejected"
            )

            Assert.equal(machine.getState(), "Idle", "State must remain Idle")
        end,
    },
    {
        name = "FSM-006: Instance independence",
        run = function()
            local transitions = createTransitions()
            local machineA = StateMachine.new("Idle", transitions)
            local machineB = StateMachine.new("Idle", transitions)

            Assert.equal(machineA.transition("Chase"), true, "Machine A transition must succeed")

            Assert.equal(machineA.getState(), "Chase", "Machine A must be Chase")
            Assert.equal(machineB.getState(), "Idle", "Machine B must remain Idle")
        end,
    },
    {
        name = "FSM-007: Unknown state rejection",
        run = function()
            local machine = StateMachine.new("Idle", createTransitions())

            Assert.equal(machine.transition("Unknown"), false, "Unknown state must be rejected")

            Assert.equal(machine.getState(), "Idle", "State must remain Idle")
        end,
    },
    {
        name = "FSM-008: Invalid initial state",
        run = function()
            local success, errorMessage = pcall(function()
                StateMachine.new("Unknown", createTransitions())
            end)

            Assert.equal(success, false, "Invalid initial state must raise an error")

            Assert.contains(
                tostring(errorMessage),
                "Invalid initial state",
                "Error must describe the invalid initial state"
            )
        end,
    },
    {
        name = "FSM-009: Explicit self-transition rejection",
        run = function()
            local transitions = {
                Idle = { "Idle", "Chase" },
                Chase = { "Idle" },
            }

            local machine = StateMachine.new("Idle", transitions)

            Assert.equal(
                machine.transition("Idle"),
                false,
                "Explicit self-transition must be rejected"
            )

            Assert.equal(machine.getState(), "Idle", "State must remain Idle")
        end,
    },
    {
        name = "FSM-010: Undefined transition target",
        run = function()
            local transitions = {
                Idle = { "Chase", "Flying" },
                Chase = { "Idle" },
            }

            local success, errorMessage = pcall(function()
                StateMachine.new("Idle", transitions)
            end)

            Assert.equal(success, false, "Undefined transition target must raise an error")

            Assert.contains(
                tostring(errorMessage),
                "Undefined transition target",
                "Error must describe the undefined transition target"
            )
        end,
    },
    {
        name = "FSM-011: External mutation protection",
        run = function()
            local transitions = {
                Idle = { "Chase" },
                Chase = { "Idle" },
            }

            local machine = StateMachine.new("Idle", transitions)

            table.insert(transitions.Idle, "Flying")

            Assert.equal(
                machine.transition("Flying"),
                false,
                "External mutation must not affect transitions"
            )

            Assert.equal(machine.getState(), "Idle", "State must remain Idle")

            Assert.equal(
                machine.transition("Chase"),
                true,
                "Original valid transition must still succeed"
            )
        end,
    },
    {
        name = "FSM-012: Empty state name rejection",
        run = function()
            local transitions = {
                [""] = { "Idle" },
                Idle = { "" },
            }

            local success, errorMessage = pcall(function()
                StateMachine.new("Idle", transitions)
            end)

            Assert.equal(success, false, "Empty state name must be rejected")

            Assert.contains(
                tostring(errorMessage),
                "Empty state name",
                "Error must describe the empty state name"
            )
        end,
    },
    {
        name = "FSM-013: Terminal state",
        run = function()
            local transitions = {
                Idle = { "Chase", "Dead" },
                Chase = { "Idle", "Attack", "Dead" },
                Attack = { "Chase", "Dead" },
                Dead = {},
            }

            local machine = StateMachine.new("Idle", transitions)

            Assert.equal(machine.transition("Dead"), true, "Transition to Dead must succeed")
            Assert.equal(machine.getState(), "Dead", "Current state must be Dead")
            Assert.equal(
                machine.transition("Idle"),
                false,
                "Terminal state must reject transitions"
            )
            Assert.equal(machine.getState(), "Dead", "State must remain Dead")
        end,
    },
    {
        name = "FSM-014: Empty transition map",
        run = function()
            local transitions: StateMachine.TransitionMap = {}

            local success, errorMessage = pcall(function()
                StateMachine.new("Idle", transitions)
            end)

            Assert.equal(success, false, "Empty transition map must raise an error")

            Assert.contains(
                tostring(errorMessage),
                "Invalid initial state",
                "Error must describe the invalid initial state"
            )
        end,
    },
}

return tests
