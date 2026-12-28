--!strict

local ServerScriptService = game:GetService("ServerScriptService")

local RequestValidator = require(ServerScriptService.EngineeringLab.Network.RequestValidator)

local Assert = require(script.Parent.Parent.helpers.Assert)

return {
    {
        name = "VAL-001: Valid finite numbers",
        run = function()
            for _, value in { 0, 10, -10, 1.5 } do
                Assert.equal(
                    RequestValidator.isFiniteNumber(value),
                    true,
                    "Finite number must be accepted"
                )
            end
        end,
    },
    {
        name = "VAL-002: Invalid numbers and types",
        run = function()
            for _, value in
                {
                    math.huge,
                    -math.huge,
                    0 / 0,
                    "10",
                    false,
                    {},
                }
            do
                Assert.equal(
                    RequestValidator.isFiniteNumber(value),
                    false,
                    "Invalid value must be rejected"
                )
            end

            Assert.equal(RequestValidator.isFiniteNumber(nil), false, "Nil must be rejected")
        end,
    },
    {
        name = "VAL-003: Valid number range",
        run = function()
            for _, value in { 0, 50, 100 } do
                Assert.equal(
                    RequestValidator.isNumberInRange(value, 0, 100),
                    true,
                    "Value within range must be accepted"
                )
            end
        end,
    },
    {
        name = "VAL-004: Invalid number range",
        run = function()
            for _, value in { -1, 101, math.huge, 0 / 0, "50" } do
                Assert.equal(
                    RequestValidator.isNumberInRange(value, 0, 100),
                    false,
                    "Invalid value must be rejected"
                )
            end
        end,
    },
    {
        name = "VAL-005: Invalid range bounds",
        run = function()
            Assert.equal(
                RequestValidator.isNumberInRange(50, 100, 0),
                false,
                "Reversed bounds must be rejected"
            )

            Assert.equal(
                RequestValidator.isNumberInRange(50, 0, math.huge),
                false,
                "Infinite bounds must be rejected"
            )

            Assert.equal(
                RequestValidator.isNumberInRange(50, 0 / 0, 100),
                false,
                "NaN bounds must be rejected"
            )
        end,
    },
    {
        name = "VAL-006: Valid strings",
        run = function()
            for _, value in { "A", "Hello", "あ" } do
                Assert.equal(
                    RequestValidator.isNonEmptyString(value, 5),
                    true,
                    "Valid string must be accepted"
                )
            end
        end,
    },
    {
        name = "VAL-007: Invalid strings",
        run = function()
            for _, value in { "", "abcdef", "あい", 123, false, {} } do
                Assert.equal(
                    RequestValidator.isNonEmptyString(value, 5),
                    false,
                    "Invalid string must be rejected"
                )
            end
        end,
    },
    {
        name = "VAL-008: Invalid string limit",
        run = function()
            for _, limit in { 0, -1, 1.5, math.huge, 0 / 0 } do
                Assert.equal(
                    RequestValidator.isNonEmptyString("A", limit),
                    false,
                    "Invalid byte limit must be rejected"
                )
            end
        end,
    },

    {
        name = "VAL-009: Valid Vector3",
        run = function()
            for _, value in
                {
                    Vector3.zero,
                    Vector3.new(10, -5, 20),
                }
            do
                Assert.equal(
                    RequestValidator.isFiniteVector3(value),
                    true,
                    "Finite Vector3 must be accepted"
                )
            end
        end,
    },
    {
        name = "VAL-010: Invalid Vector3 type",
        run = function()
            for _, value in
                {
                    10,
                    "Vector3",
                    Vector2.zero,
                    { X = 0, Y = 0, Z = 0 },
                }
            do
                Assert.equal(
                    RequestValidator.isFiniteVector3(value),
                    false,
                    "Invalid Vector3 type must be rejected"
                )
            end
        end,
    },
    {
        name = "VAL-011: Non-finite Vector3 components",
        run = function()
            for _, invalid in { math.huge, -math.huge, 0 / 0 } do
                for _, value in
                    {
                        Vector3.new(invalid, 0, 0),
                        Vector3.new(0, invalid, 0),
                        Vector3.new(0, 0, invalid),
                    }
                do
                    Assert.equal(
                        RequestValidator.isFiniteVector3(value),
                        false,
                        "Non-finite component must be rejected"
                    )
                end
            end
        end,
    },
}
