--!strict

local ServerScriptService = game:GetService("ServerScriptService")

local DamageService = require(ServerScriptService.EngineeringLab.Combat.DamageService)

local Assert = require(script.Parent.Parent.helpers.Assert)

local function withTestHumanoid(initialHealth: number, runTest: (Humanoid) -> ()): ()
    local character = Instance.new("Model")
    character.Name = "DamageTestCharacter"

    local humanoid = Instance.new("Humanoid")
    humanoid.RequiresNeck = false
    humanoid.MaxHealth = 100
    humanoid.Parent = character

    character.Parent = workspace
    humanoid.Health = initialHealth

    local success, testError = pcall(function()
        runTest(humanoid)
        return nil
    end)

    character:Destroy()

    if not success then
        error(tostring(testError), 0)
    end
end

return {
    {
        name = "DMG-001: Apply valid damage",
        run = function()
            withTestHumanoid(100, function(humanoid)
                local appliedDamage = DamageService.applyDamage(humanoid, 10)

                Assert.equal(humanoid.Health, 90, "Health must decrease")
                Assert.equal(appliedDamage, 10, "Applied damage")
            end)
        end,
    },
    {
        name = "DMG-002: Lethal damage",
        run = function()
            withTestHumanoid(5, function(humanoid)
                local appliedDamage = DamageService.applyDamage(humanoid, 10)

                Assert.equal(humanoid.Health, 0, "Health must reach zero")
                Assert.equal(appliedDamage, 5, "Actual damage must be capped")
            end)
        end,
    },
    {
        name = "DMG-003: Reject damage to dead target",
        run = function()
            withTestHumanoid(0, function(humanoid)
                local appliedDamage = DamageService.applyDamage(humanoid, 10)

                Assert.equal(humanoid.Health, 0, "Health must remain zero")
                Assert.equal(appliedDamage, 0, "Dead target takes no damage")
            end)
        end,
    },
    {
        name = "DMG-004: Invalid damage amount",
        run = function()
            withTestHumanoid(100, function(humanoid)
                for _, damageAmount in ipairs({
                    0,
                    -10,
                    math.huge,
                    -math.huge,
                    0 / 0,
                }) do
                    local success = pcall(function()
                        DamageService.applyDamage(humanoid, damageAmount)
                    end)

                    Assert.equal(success, false, "Invalid damage must be rejected")
                    Assert.equal(humanoid.Health, 100, "Health must be preserved")
                end
            end)
        end,
    },
    {
        name = "DMG-005: Respect ForceField protection",
        run = function()
            withTestHumanoid(100, function(humanoid)
                local forceField = Instance.new("ForceField")
                forceField.Parent = humanoid.Parent

                local appliedDamage = DamageService.applyDamage(humanoid, 10)

                Assert.equal(humanoid.Health, 100, "Protected health")
                Assert.equal(appliedDamage, 0, "Protected target takes no damage")
            end)
        end,
    },
}
