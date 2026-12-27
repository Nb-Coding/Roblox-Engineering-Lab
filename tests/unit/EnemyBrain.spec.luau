--!strict

local ServerScriptService = game:GetService("ServerScriptService")

local EnemyBrain = require(ServerScriptService.EngineeringLab.Enemy.EnemyBrain)

local Assert = require(script.Parent.Parent.helpers.Assert)

return {
    {
        name = "ENB-001: Initial state",
        run = function()
            local brain = EnemyBrain.new()

            Assert.equal(brain.getState(), "Idle", "Initial state must be Idle")
        end,
    },
    {
        name = "ENB-002: No target",
        run = function()
            local brain = EnemyBrain.new()

            Assert.equal(brain.update(100, nil), "Idle", "Enemy without a target must remain Idle")
        end,
    },
    {
        name = "ENB-003: Outside detection range",
        run = function()
            local brain = EnemyBrain.new()

            Assert.equal(brain.update(100, 61), "Idle", "Enemy must ignore distant targets")
        end,
    },
    {
        name = "ENB-004: Detection boundary",
        run = function()
            local brain = EnemyBrain.new()

            Assert.equal(
                brain.update(100, 60),
                "Chase",
                "Enemy must chase targets at detection boundary"
            )
        end,
    },
    {
        name = "ENB-005: Outside attack range",
        run = function()
            local brain = EnemyBrain.new()

            Assert.equal(
                brain.update(100, 7),
                "Chase",
                "Enemy must chase targets outside attack range"
            )
        end,
    },
    {
        name = "ENB-006: Attack boundary",
        run = function()
            local brain = EnemyBrain.new()

            Assert.equal(
                brain.update(100, 6),
                "Attack",
                "Enemy must attack targets at attack boundary"
            )
        end,
    },
    {
        name = "ENB-011: Hold Attack for a short time out of range",
        run = function()
            local brain = EnemyBrain.new()
            brain.update(100, 5, false, 0)

            Assert.equal(brain.update(100, 6.5, false, 0), "Attack", "Must hold at first")
            Assert.equal(brain.update(100, 6.5, false, 0.59), "Attack", "Must still hold")
            Assert.equal(brain.update(100, 6.5, false, 0.6), "Chase", "Grace has elapsed")
            Assert.equal(brain.update(100, 6.5, false, 0.7), "Chase", "Must not hold from Chase")
        end,
    },
    {
        name = "ENB-012: Returning into range resets the grace timer",
        run = function()
            local brain = EnemyBrain.new()
            brain.update(100, 5, false, 0)
            brain.update(100, 6.5, false, 0)

            Assert.equal(brain.update(100, 6, false, 0.5), "Attack", "Back in range")
            Assert.equal(brain.update(100, 6.5, false, 1), "Attack", "A new grace period")
            Assert.equal(brain.update(100, 6.5, false, 1.5), "Attack", "Must still hold")
            Assert.equal(brain.update(100, 6.5, false, 1.7), "Chase", "Grace has elapsed")
        end,
    },
    {
        name = "ENB-013: Chase at once beyond the exit range",
        run = function()
            local brain = EnemyBrain.new()
            brain.update(100, 5, false, 0)

            Assert.equal(brain.update(100, 7, false, 0), "Attack", "7 studs may be held")
            Assert.equal(brain.update(100, 7.1, false, 0.1), "Chase", "Beyond 7 studs")
        end,
    },
    {
        name = "ENB-014: Death and lost sight override the grace period",
        run = function()
            local brain = EnemyBrain.new()
            brain.update(100, 5, false, 0)
            brain.update(100, 6.5, false, 0)

            Assert.equal(brain.update(100, nil, true, 0.1), "Search", "Lost sight")
            Assert.equal(brain.update(100, 6.5, true, 0.2), "Chase", "Grace must not resume")

            brain.update(100, 5, false, 0.3)
            brain.update(100, 6.5, false, 0.4)
            Assert.equal(brain.update(0, 6.5, false, 0.5), "Dead", "Death takes priority")
        end,
    },
    {
        name = "ENB-015: Reset the grace period for another target",
        run = function()
            local brain = EnemyBrain.new()
            brain.update(100, 5, false, 0)
            brain.update(100, 6.5, false, 0)
            brain.resetAttackGrace()

            Assert.equal(brain.update(100, 6.5, false, 0.1), "Chase", "Must not inherit grace")
        end,
    },
    {
        name = "ENB-016: No grace period without a time",
        run = function()
            local brain = EnemyBrain.new()
            brain.update(100, 5)

            Assert.equal(brain.update(100, 6.1), "Chase", "Earlier calls keep their behavior")
        end,
    },
    {
        name = "Search: Lost target while chasing",
        run = function()
            local brain = EnemyBrain.new()

            brain.update(100, 20)

            Assert.equal(
                brain.update(100, nil, true),
                "Search",
                "Enemy must search after losing its target"
            )
        end,
    },
    {
        name = "Search: Lost target while attacking",
        run = function()
            local brain = EnemyBrain.new()

            brain.update(100, 3)

            Assert.equal(
                brain.update(100, nil, true),
                "Search",
                "Enemy must search after losing an attack target"
            )
        end,
    },
    {
        name = "Search: Memory expired",
        run = function()
            local brain = EnemyBrain.new()

            brain.update(100, 20)

            Assert.equal(brain.update(100, nil, true), "Search", "Enemy must enter Search")

            Assert.equal(
                brain.update(100, nil, false),
                "Idle",
                "Enemy must stop searching when memory expires"
            )
        end,
    },
    {
        name = "Search: Target rediscovered",
        run = function()
            local brain = EnemyBrain.new()

            brain.update(100, 20)

            Assert.equal(brain.update(100, nil, true), "Search", "Enemy must enter Search")

            Assert.equal(brain.update(100, 20, true), "Chase", "Enemy must resume chasing")
        end,
    },
    {
        name = "Search: Target rediscovered in attack range",
        run = function()
            local brain = EnemyBrain.new()

            brain.update(100, 20)

            Assert.equal(brain.update(100, nil, true), "Search", "Enemy must enter Search")

            Assert.equal(
                brain.update(100, 3, true),
                "Attack",
                "Enemy must attack the rediscovered target"
            )
        end,
    },
    {
        name = "Search: Death priority",
        run = function()
            local brain = EnemyBrain.new()

            brain.update(100, 20)

            Assert.equal(brain.update(100, nil, true), "Search", "Enemy must enter Search")

            Assert.equal(
                brain.update(0, nil, true),
                "Dead",
                "Death must take priority over searching"
            )
        end,
    },
}
