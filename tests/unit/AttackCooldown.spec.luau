--!strict

local ServerScriptService = game:GetService("ServerScriptService")

local AttackCooldown = require(ServerScriptService.EngineeringLab.Combat.AttackCooldown)

local Assert = require(script.Parent.Parent.helpers.Assert)

return {
    {
        name = "ATK-001: First attack",
        run = function()
            local cooldown = AttackCooldown.new(1.5)

            Assert.equal(cooldown.tryAttack(0), true, "First attack must succeed")
        end,
    },
    {
        name = "ATK-002: Duplicate attack",
        run = function()
            local cooldown = AttackCooldown.new(1.5)

            cooldown.tryAttack(10)

            Assert.equal(cooldown.tryAttack(10), false, "Duplicate attack must be rejected")
        end,
    },
    {
        name = "ATK-003: Before cooldown boundary",
        run = function()
            local cooldown = AttackCooldown.new(1.5)

            cooldown.tryAttack(10)

            Assert.equal(
                cooldown.tryAttack(11.49),
                false,
                "Attack during cooldown must be rejected"
            )
        end,
    },
    {
        name = "ATK-004: Cooldown boundary",
        run = function()
            local cooldown = AttackCooldown.new(1.5)

            cooldown.tryAttack(10)

            Assert.equal(cooldown.tryAttack(11.5), true, "Attack at cooldown boundary must succeed")
        end,
    },
    {
        name = "ATK-005: Rejected attack preservation",
        run = function()
            local cooldown = AttackCooldown.new(1.5)

            cooldown.tryAttack(10)

            Assert.equal(cooldown.tryAttack(11), false, "Early attack must be rejected")

            Assert.equal(cooldown.tryAttack(11.5), true, "Rejected attack must not extend cooldown")
        end,
    },
    {
        name = "ATK-006: Instance independence",
        run = function()
            local cooldownA = AttackCooldown.new(1.5)
            local cooldownB = AttackCooldown.new(1.5)

            Assert.equal(cooldownA.tryAttack(10), true, "Attack A must succeed")

            Assert.equal(cooldownB.tryAttack(10), true, "Attack B must succeed independently")
        end,
    },
    {
        name = "ATK-007: Cooldown restart",
        run = function()
            local cooldown = AttackCooldown.new(1.5)

            cooldown.tryAttack(10)

            Assert.equal(cooldown.tryAttack(11.5), true, "Second attack must succeed")

            Assert.equal(cooldown.tryAttack(12), false, "Successful attack must restart cooldown")

            Assert.equal(cooldown.tryAttack(13), true, "Third attack must succeed")
        end,
    },
    {
        name = "ATK-008: Invalid cooldown",
        run = function()
            for _, value in ipairs({ -1, math.huge, -math.huge, 0 / 0 }) do
                local success = pcall(function()
                    AttackCooldown.new(value)
                end)

                Assert.equal(success, false, "Invalid cooldown must be rejected")
            end
        end,
    },
    {
        name = "ATK-009: Zero cooldown",
        run = function()
            local cooldown = AttackCooldown.new(0)

            Assert.equal(cooldown.tryAttack(10), true, "First attack")
            Assert.equal(cooldown.tryAttack(10), true, "Zero cooldown")
        end,
    },
    {
        name = "ATK-010: Invalid timestamp",
        run = function()
            local cooldown = AttackCooldown.new(1.5)

            for _, value in ipairs({ -1, math.huge, -math.huge, 0 / 0 }) do
                local success = pcall(function()
                    cooldown.tryAttack(value)
                end)

                Assert.equal(success, false, "Invalid timestamp must be rejected")
            end
        end,
    },
    {
        name = "ATK-011: State preservation after invalid timestamp",
        run = function()
            local cooldown = AttackCooldown.new(1.5)

            cooldown.tryAttack(10)

            local success = pcall(function()
                cooldown.tryAttack(0 / 0)
            end)

            Assert.equal(success, false, "Invalid timestamp must be rejected")
            Assert.equal(cooldown.tryAttack(11), false, "Cooldown must be preserved")
            Assert.equal(cooldown.tryAttack(11.5), true, "Valid attack must succeed")
        end,
    },
}
