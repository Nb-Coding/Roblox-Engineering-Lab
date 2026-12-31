--!strict

local ServerScriptService = game:GetService("ServerScriptService")
local EngineeringLab = ServerScriptService.EngineeringLab

local SecureRemoteHandler = require(
    EngineeringLab.Network.SecureRemoteHandler
)
local RequestValidator = require(
    EngineeringLab.Network.RequestValidator
)
local SkillService = require(
    EngineeringLab.Skill.SkillService
)

local Assert = require(script.Parent.Parent.helpers.Assert)

local function createTestHumanoid(container: Folder): Humanoid
    local character = Instance.new("Model")
    local humanoid = Instance.new("Humanoid")

    humanoid.MaxHealth = 100
    humanoid.Health = 50
    humanoid.Parent = character
    character.Parent = container

    return humanoid
end

local function createTestNetwork()
    local container = Instance.new("Folder")
    local first = createTestHumanoid(container)
    local second = createTestHumanoid(container)

    local now = 0

    local function getTime(): number
        return now
    end

    local skillService = SkillService.new({
        getHumanoid = function(userId)
            if userId == 100 then
                return first
            elseif userId == 200 then
                return second
            end

            return nil
        end,
        getTime = getTime,
    })

    local handler = SecureRemoteHandler.new({
        capacity = 2,
        refillPerSecond = 1,
        getTime = getTime,

        validatePayload = function(payload)
            return RequestValidator.isNonEmptyString(payload, 32)
        end,

        executeRequest = function(userId, payload)
            skillService.tryUseSkill(userId, payload)
        end,
    })

    return {
        container = container,
        first = first,
        second = second,
        handler = handler,
        skillService = skillService,

        setTime = function(newTime: number)
            now = newTime
        end,
    }
end

type TestNetwork = typeof(createTestNetwork())

local function withTestNetwork(runTest: (TestNetwork) -> ()): ()
    local network = createTestNetwork()

    local success, testError = pcall(function()
        runTest(network)
        return nil
    end)

    network.container:Destroy()

    if not success then
        error(tostring(testError), 0)
    end
end

return {
    {
        name = "SNW-001: Valid heal request",
        run = function()
            withTestNetwork(function(network)
                Assert.equal(
                    network.handler.handleRequest(100, "Heal"),
                    true,
                    "Valid request must succeed"
                )

                Assert.equal(network.first.Health, 70, "Health must increase")
            end)
        end,
    },
    {
        name = "SNW-002: Reject tampered payload",
        run = function()
            withTestNetwork(function(network)
                local success, reason = network.handler.handleRequest(100, {
                    skillId = "Heal",
                    amount = 1000,
                })

                Assert.equal(success, false, "Invalid payload")
                Assert.equal(reason, "InvalidPayload", "Rejection reason")

                Assert.equal(
                    network.handler.handleRequest(100, "Heal", 1000),
                    false,
                    "Extra argument must be rejected"
                )

                Assert.equal(network.first.Health, 50, "Health must be preserved")
            end)
        end,
    },
    {
        name = "SNW-003: Reject unknown skill",
        run = function()
            withTestNetwork(function(network)
                network.handler.handleRequest(100, "Flying")

                Assert.equal(network.first.Health, 50, "Health must be preserved")
            end)
        end,
    },
    {
        name = "SNW-004: Independent player limits",
        run = function()
            withTestNetwork(function(network)
                network.handler.handleRequest(100, "Heal")
                network.handler.handleRequest(100, "Heal")
                network.handler.handleRequest(200, "Heal")

                Assert.equal(network.first.Health, 70, "Cooldown must apply")
                Assert.equal(network.second.Health, 70, "Second player must heal")

                local success, reason =
                    network.handler.handleRequest(100, "Heal")

                Assert.equal(success, false, "Rate limit must apply")
                Assert.equal(reason, "RateLimited", "Rejection reason")

                network.setTime(3)
                network.handler.handleRequest(100, "Heal")

                Assert.equal(network.first.Health, 90, "Cooldown must expire")
            end)
        end,
    },
    {
        name = "SNW-005: Remove player state",
        run = function()
            withTestNetwork(function(network)
                network.handler.handleRequest(100, "Heal")
                network.handler.handleRequest(100, "Heal")
                network.handler.handleRequest(200, "Heal")
                network.handler.handleRequest(200, "Heal")

                network.handler.removePlayer(100)
                network.skillService.removePlayer(100)

                network.handler.handleRequest(100, "Heal")

                Assert.equal(network.first.Health, 90, "State must be reset")

                Assert.equal(
                    network.handler.handleRequest(200, "Heal"),
                    false,
                    "Other player's state must be preserved"
                )

                Assert.equal(network.second.Health, 70, "Health must be preserved")
            end)
        end,
    },
}