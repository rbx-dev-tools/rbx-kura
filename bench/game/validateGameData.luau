-- Whether a value is the data of the test game: every count a number, every list a table, and an
-- optional list absent or a table. This is the validation a build runs on a record it loads
-- (requirement I4).
local GameFormat = require("./GameFormat")
local asTable = require("../../src/libraries/asTable")

local COUNTS = { "rev", "earned", "coins" }
local LISTS = { "items", "sent", "received", "deposits", "purchases", "refunds", "notes", "migrations" }

local function validateGameData(value: unknown): boolean
    local fields = asTable(value)
    if fields == nil then
        return false
    end
    for _, name in COUNTS do
        if typeof(fields[name]) ~= "number" then
            return false
        end
    end
    for _, name in LISTS do
        if asTable(fields[name]) == nil then
            return false
        end
    end
    for _, name in GameFormat.OPTIONAL_LISTS do
        if fields[name] ~= nil and asTable(fields[name]) == nil then
            return false
        end
    end
    return true
end

return validateGameData
