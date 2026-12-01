-- How many tables a value holds, itself included: what a full deepFreeze has to freeze.
local asTable = require("../../src/libraries/asTable")

local function countTables(value: unknown): number
    local fields = asTable(value)
    if fields == nil then
        return 0
    end
    local count = 1
    for _, item in fields do
        count += countTables(item)
    end
    return count
end

return countTables
