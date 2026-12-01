-- Freezes a value and every table inside it, so a change in place raises. Used on every value
-- handed out in Studio and in tests (design 9.1). A table already frozen is walked all the same,
-- since `table.freeze` is shallow and a game may have frozen a table whose children still change;
-- a table frozen whole once is in `deepFrozen` and is not walked again.
local asTable = require("./asTable")
local deepFrozen = require("./deepFrozen")

local function deepFreeze(value: unknown)
    local fields = asTable(value)
    if fields == nil or deepFrozen[fields] then
        return
    end
    if not table.isfrozen(fields) then
        table.freeze(fields)
    end
    -- Marked before its children are walked, so a cycle ends here.
    deepFrozen[fields] = true
    for _, item in fields do
        deepFreeze(item)
    end
end

return deepFreeze
