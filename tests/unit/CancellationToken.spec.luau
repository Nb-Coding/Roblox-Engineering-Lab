--!strict

local ServerScriptService = game:GetService("ServerScriptService")

local CancellationToken = require(ServerScriptService.EngineeringLab.Core.CancellationToken)

local Assert = require(script.Parent.Parent.helpers.Assert)

return {
    {
        name = "CAN-001: Initial active state",
        run = function()
            local token = CancellationToken.new()

            Assert.equal(token.isCancellationRequested(), false, "New token must not be cancelled")
        end,
    },
    {
        name = "CAN-002: Request cancellation",
        run = function()
            local token = CancellationToken.new()

            token.cancel()

            Assert.equal(token.isCancellationRequested(), true, "Token must record cancellation")
        end,
    },
    {
        name = "CAN-003: Repeated cancellation",
        run = function()
            local token = CancellationToken.new()

            for _ = 1, 3 do
                token.cancel()

                Assert.equal(
                    token.isCancellationRequested(),
                    true,
                    "Repeated cancellation must be safe"
                )
            end
        end,
    },
    {
        name = "CAN-004: Instance independence",
        run = function()
            local firstToken = CancellationToken.new()
            local secondToken = CancellationToken.new()

            firstToken.cancel()

            Assert.equal(
                firstToken.isCancellationRequested(),
                true,
                "First token must be cancelled"
            )

            Assert.equal(
                secondToken.isCancellationRequested(),
                false,
                "Second token must remain active"
            )
        end,
    },
}
