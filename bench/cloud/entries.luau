-- The entries of a value that should be a table, and none when it is anything else: what lets a
-- loop go over a field of a decoded answer without trusting its shape.
local asTable = require("../../src/libraries/asTable")

local function entries(value: unknown): { [unknown]: unknown }
    local fields = asTable(value)
    if fields == nil then
        return {}
    end
    return fields
end

return entries
