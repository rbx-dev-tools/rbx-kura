-- Every table reachable from a value, as a set, stopping at the tables already in `known`: run on
-- the old value with an empty `known`, then on the new one with the old set, it gives the tables
-- the operation made and kept (the retained allocations, exactly).
local function collectTables(value: unknown, known: { [unknown]: boolean }, into: { [unknown]: boolean })
    if type(value) ~= "table" or known[value] or into[value] then
        return
    end
    into[value] = true
    -- The cast states what the check above proved.
    for _, item in value :: { [unknown]: unknown } do
        collectTables(item, known, into)
    end
end

return collectTables
