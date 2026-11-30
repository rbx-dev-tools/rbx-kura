-- A deep copy of a storable value: tables are copied, and so are buffers, because a buffer is a
-- mutable reference: shared between a default and every profile made from it, a write into one
-- would change them all (the defect Scribe fixed in ProfileStore). Everything else is returned as
-- it is.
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
        copy[key] = deepCopy(item)
    end
    return copy
end

return deepCopy
