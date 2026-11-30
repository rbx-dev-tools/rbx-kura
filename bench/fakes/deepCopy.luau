-- A deep copy of a storable value. Values cross the data store boundary by copy, as they cross a
-- serialisation in Roblox: neither side can change what the other holds. A buffer is a mutable
-- reference, so it is copied too.
local asTable = require("../../src/libraries/asTable")

local function deepCopy(value: unknown): unknown
    if type(value) == "buffer" then
        local copy = buffer.create(buffer.len(value))
        buffer.copy(copy, 0, value)
        return copy
    end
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
