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
        name = "ENB-007: Target leaves attack range",
        run = function()
            local brain = EnemyBrain.new()

            Assert.equal(brain.update(100, 5), "Attack", "Enemy must enter Attack")

            Assert.equal(brain.update(100, 10), "Chase", "Enemy must resume chasing")
        end,
    },
    {
        name = "ENB-008: Target lost",
        run = function()
            local brain = EnemyBrain.new()

            Assert.equal(brain.update(100, 20), "Chase", "Enemy must enter Chase")

            Assert.equal(brain.update(100, nil), "Idle", "Enemy must return to Idle")
        end,
    },
    {
        name = "ENB-009: Death",
        run = function()
            local brain = EnemyBrain.new()

            Assert.equal(brain.update(0, 3), "Dead", "Death must take priority over attacking")
        end,
    },
    {
        name = "ENB-010: Dead state persistence",
        run = function()
            local brain = EnemyBrain.new()

            Assert.equal(brain.update(0, 3), "Dead", "Enemy must enter Dead")

            Assert.equal(brain.update(100, 3), "Dead", "Dead enemy must not resume actions")

            Assert.equal(brain.getState(), "Dead", "Internal state must remain Dead")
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
