--!strict

local ServerScriptService = game:GetService("ServerScriptService")
local Network = ServerScriptService.EngineeringLab.Network

local SecureRemoteHandler = require(Network.SecureRemoteHandler)
local RequestValidator = require(Network.RequestValidator)
local Assert = require(script.Parent.Parent.helpers.Assert)

local function createTestHandler()
    local executedUsers: { number } = {}

    local handler = SecureRemoteHandler.new({
        capacity = 2,
        refillPerSecond = 1,

        getTime = function()
            return 0
        end,

        validatePayload = function(payload)
            return RequestValidator.isNonEmptyString(payload, 32)
        end,

        executeRequest = function(userId, _payload)
            table.insert(executedUsers, userId)
        end,
    })

    return handler, executedUsers
end

return {
    {
        name = "SRH-001: Valid request",
        run = function()
            local handler, executedUsers = createTestHandler()

            local success = handler.handleRequest(100, "UseSkill")

            Assert.equal(success, true, "Valid request must succeed")
            Assert.equal(#executedUsers, 1, "Request must be executed")
            Assert.equal(executedUsers[1], 100, "Correct user")
        end,
    },
    {
        name = "SRH-002: Invalid payload",
        run = function()
            local handler, executedUsers = createTestHandler()

            local success, reason = handler.handleRequest(100, 123)

            Assert.equal(success, false, "Invalid payload must be rejected")
            Assert.equal(reason, "InvalidPayload", "Rejection reason")
            Assert.equal(#executedUsers, 0, "Must not execute")
        end,
    },
    {
        name = "SRH-003: Rate limit",
        run = function()
            local handler, executedUsers = createTestHandler()

            handler.handleRequest(100, "UseSkill")
            handler.handleRequest(100, "UseSkill")

            local success, reason = handler.handleRequest(100, "UseSkill")

            Assert.equal(success, false, "Excess request must be rejected")
            Assert.equal(reason, "RateLimited", "Rejection reason")
            Assert.equal(#executedUsers, 2, "Only two executions")
        end,
    },

    {
        name = "SRH-004: User independence",
        run = function()
            local handler, executedUsers = createTestHandler()

            handler.handleRequest(100, "UseSkill")
            handler.handleRequest(100, "UseSkill")

            local success = handler.handleRequest(200, "UseSkill")

            Assert.equal(success, true, "Another user must be accepted")
            Assert.equal(#executedUsers, 3, "Independent rate limits")
        end,
    },
    {
        name = "SRH-005: Invalid requests consume tokens",
        run = function()
            local handler, executedUsers = createTestHandler()

            handler.handleRequest(100, 123)
            handler.handleRequest(100, false)

            local success, reason = handler.handleRequest(100, "UseSkill")

            Assert.equal(success, false, "Tokens must be exhausted")
            Assert.equal(reason, "RateLimited", "Rejection reason")
            Assert.equal(#executedUsers, 0, "Must not execute")
        end,
    },
    {
        name = "SRH-006: Remove player state",
        run = function()
            local handler, executedUsers = createTestHandler()

            handler.handleRequest(100, "UseSkill")
            handler.handleRequest(100, "UseSkill")

            handler.removePlayer(100)

            local success = handler.handleRequest(100, "UseSkill")

            Assert.equal(success, true, "Player state must be reset")
            Assert.equal(#executedUsers, 3, "Request must be executed")
        end,
    },
    {
        name = "SRH-007: Validation error",
        run = function()
            local executed = false

            local handler = SecureRemoteHandler.new({
                capacity = 2,
                refillPerSecond = 1,
                getTime = function()
                    return 0
                end,
                validatePayload = function(_payload)
                    error("Validation failed")
                end,
                executeRequest = function(_userId, _payload)
                    executed = true
                end,
            })

            local success, reason = handler.handleRequest(100, "UseSkill")

            Assert.equal(success, false, "Validation error must be rejected")
            Assert.equal(reason, "ValidationError", "Rejection reason")
            Assert.equal(executed, false, "Must not execute")
        end,
    },
    {
        name = "SRH-008: Execution error",
        run = function()
            local handler = SecureRemoteHandler.new({
                capacity = 2,
                refillPerSecond = 1,
                getTime = function()
                    return 0
                end,
                validatePayload = function(_payload)
                    return true
                end,
                executeRequest = function(_userId, _payload)
                    error("Execution failed")
                end,
            })

            local success, reason = handler.handleRequest(100, "UseSkill")

            Assert.equal(success, false, "Execution error must be handled")
            Assert.equal(reason, "ExecutionError", "Rejection reason")
        end,
    },
    {
        name = "SRH-009: Reject extra arguments",
        run = function()
            local handler, executedUsers = createTestHandler()

            local success, reason = handler.handleRequest(100, "UseSkill", "Extra")

            Assert.equal(success, false, "Extra arguments must be rejected")
            Assert.equal(reason, "InvalidPayload", "Rejection reason")
            Assert.equal(#executedUsers, 0, "Must not execute")
        end,
    },
    {
        name = "SRH-010: Reject missing payload",
        run = function()
            local handler = SecureRemoteHandler.new({
                capacity = 2,
                refillPerSecond = 1,
                getTime = function()
                    return 0
                end,
                validatePayload = function(_payload)
                    return true
                end,
                executeRequest = function(_userId, _payload)
                    error("Must not execute")
                end,
            })

            local success, reason = handler.handleRequest(100)

            Assert.equal(success, false, "Missing payload must be rejected")
            Assert.equal(reason, "InvalidPayload", "Rejection reason")
        end,
    },
}
