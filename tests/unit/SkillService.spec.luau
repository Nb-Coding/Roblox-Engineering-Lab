--!strict

local ServerScriptService = game:GetService("ServerScriptService")

local SkillService = require(ServerScriptService.EngineeringLab.Skill.SkillService)

local Assert = require(script.Parent.Parent.helpers.Assert)

local function withTestHumanoid(runTest: (Humanoid) -> ()): ()
    local character = Instance.new("Model")
    local humanoid = Instance.new("Humanoid")

    humanoid.MaxHealth = 100
    humanoid.Health = 50
    humanoid.Parent = character

    local success, testError = pcall(function()
        runTest(humanoid)
        return nil
    end)

    character:Destroy()

    if not success then
        error(tostring(testError), 0)
    end
end

local function createTestService(humanoid: Humanoid?)
    local now = 0

    local service = SkillService.new({
        getHumanoid = function(userId: number)
            if userId == 100 then
                return humanoid
            end

            return nil
        end,

        getTime = function()
            return now
        end,
    })

    local function setTime(newTime: number): ()
        now = newTime
    end

    return service, setTime
end

return {
    {
        name = "SKL-001: Valid heal",
        run = function()
            withTestHumanoid(function(humanoid)
                local service = createTestService(humanoid)

                local success = service.tryUseSkill(100, "Heal")

                Assert.equal(success, true, "Heal must succeed")
                Assert.equal(humanoid.Health, 70, "Health must increase")
            end)
        end,
    },
    {
        name = "SKL-002: Unknown skill",
        run = function()
            withTestHumanoid(function(humanoid)
                local service = createTestService(humanoid)

                local success, reason = service.tryUseSkill(100, "Flying")

                Assert.equal(success, false, "Unknown skill must be rejected")
                Assert.equal(reason, "UnknownSkill", "Rejection reason")
                Assert.equal(humanoid.Health, 50, "Health must be preserved")
            end)
        end,
    },
    {
        name = "SKL-003: Character unavailable",
        run = function()
            local service = createTestService(nil)

            local success, reason = service.tryUseSkill(100, "Heal")

            Assert.equal(success, false, "Missing character must be rejected")
            Assert.equal(reason, "CharacterUnavailable", "Rejection reason")
        end,
    },

    {
        name = "SKL-004: Maximum health limit",
        run = function()
            withTestHumanoid(function(humanoid)
                humanoid.Health = 90

                local service = createTestService(humanoid)
                local success = service.tryUseSkill(100, "Heal")

                Assert.equal(success, true, "Heal must succeed")
                Assert.equal(humanoid.Health, 100, "Health must not exceed MaxHealth")
            end)
        end,
    },
    {
        name = "SKL-005: Reject dead character",
        run = function()
            withTestHumanoid(function(humanoid)
                humanoid.Health = 0

                local service = createTestService(humanoid)
                local success, reason = service.tryUseSkill(100, "Heal")

                Assert.equal(success, false, "Dead character must not use skill")
                Assert.equal(reason, "CharacterDead", "Rejection reason")
                Assert.equal(humanoid.Health, 0, "Dead character must not be healed")
            end)
        end,
    },
    {
        name = "SKL-006: Skill cooldown",
        run = function()
            withTestHumanoid(function(humanoid)
                local service, setTime = createTestService(humanoid)

                Assert.equal(service.tryUseSkill(100, "Heal"), true, "First heal must succeed")

                setTime(2.999)

                local success, reason = service.tryUseSkill(100, "Heal")

                Assert.equal(success, false, "Cooldown must reject")
                Assert.equal(reason, "Cooldown", "Rejection reason")
                Assert.equal(humanoid.Health, 70, "Health must be preserved")

                setTime(3)

                Assert.equal(
                    service.tryUseSkill(100, "Heal"),
                    true,
                    "Heal at cooldown boundary must succeed"
                )

                Assert.equal(humanoid.Health, 90, "Second heal")
            end)
        end,
    },
    {
        name = "SKL-007: Player independence",
        run = function()
            withTestHumanoid(function(firstHumanoid)
                withTestHumanoid(function(secondHumanoid)
                    local service = SkillService.new({
                        getHumanoid = function(userId: number)
                            if userId == 100 then
                                return firstHumanoid
                            elseif userId == 200 then
                                return secondHumanoid
                            end

                            return nil
                        end,

                        getTime = function()
                            return 0
                        end,
                    })

                    Assert.equal(
                        service.tryUseSkill(100, "Heal"),
                        true,
                        "First player must succeed"
                    )

                    Assert.equal(
                        service.tryUseSkill(200, "Heal"),
                        true,
                        "Second player must succeed"
                    )

                    Assert.equal(firstHumanoid.Health, 70, "First player health")
                    Assert.equal(secondHumanoid.Health, 70, "Second player health")
                end)
            end)
        end,
    },
    {
        name = "SKL-008: Remove player state",
        run = function()
            withTestHumanoid(function(humanoid)
                local service = createTestService(humanoid)

                service.tryUseSkill(100, "Heal")

                service.removePlayer(100)

                Assert.equal(
                    service.tryUseSkill(100, "Heal"),
                    true,
                    "Player cooldown must be reset"
                )

                Assert.equal(humanoid.Health, 90, "Second heal must succeed")
            end)
        end,
    },
}
