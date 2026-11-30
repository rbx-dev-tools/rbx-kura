-- A deep copy of a storable value. Values cross the data store boundary by copy, as they cross a
-- serialisation in Roblox: neither side can change what the other holds.
local asTable = require("./asTable")

local function deepCopy(value: unknown): unknown
    local source = asTable(value)
    if source == nil then
        return value
    end
    local copy: { [unknown]: unknown } = {}
    for key, item in source do
        copy[key] = deepCopy(item)
    end
    return copy
end

return deepCopy
