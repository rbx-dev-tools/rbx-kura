-- A deep copy of a storable value: tables are copied, and so are buffers, because a buffer is a
-- mutable reference: shared between a default and every profile made from it, a write into one
-- would change them all (the defect Scribe fixed in ProfileStore). Everything else is returned as
-- it is. Values cross the data store boundary by copy, as they cross a serialisation in Roblox:
-- neither side can change what the other holds.
--
-- The copy is built key by key in the order the source is iterated, so it iterates in the order
-- the copies always did (a `table.clone` would keep the source's layout and its metatable). Any
-- other leaf is copied without a call: most of a profile is leaves, and this runs at every read
-- and write.
local asTable = require("./asTable")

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
        local kind = type(item)
        copy[key] = if kind == "table" or kind == "buffer" then deepCopy(item) else item
    end
    return copy
end

return deepCopy
