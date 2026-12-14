--!strict

local Assert = {}
function Assert.equal<T>(actual: T, expected: T, message: string): ()
    if actual ~= expected then
        error(
            string.format(
                "%s\nExpected: %s\nActual: %s",
                message,
                tostring(expected),
                tostring(actual)
            ),
            2
        )
    end
end

function Assert.contains(actual: string, expected: string, message: string): ()
    if string.find(actual, expected, 1, true) == nil then
        error(
            string.format("%s\nExpected to contain: %s\nActual: %s", message, expected, actual),
            2
        )
    end
end

return Assert
