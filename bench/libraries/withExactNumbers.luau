-- A copy of a value with every number replaced by its exact text (`exactNumber`), for JSON, whose
-- numbers cannot carry -0, the infinities nor NaN. `createFieldReader` reads them back.
local asTable = require("../../src/libraries/asTable")
local exactNumber = require("./exactNumber")

local function withExactNumbers(value: unknown): unknown
    if type(value) == "number" then
        return exactNumber(value)
    end
    local fields = asTable(value)
    if fields == nil then
        return value
    end
    local copy: { [unknown]: unknown } = {}
    for key, item in fields do
        copy[key] = withExactNumbers(item)
    end
    return copy
end

return withExactNumbers
