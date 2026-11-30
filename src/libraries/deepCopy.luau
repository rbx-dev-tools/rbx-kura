-- A deep copy of a storable value: tables are copied, everything else is returned as it is.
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
