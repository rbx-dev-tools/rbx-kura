-- A list of literals as a plain `{ string }`: a list of one union of literals is not one, since the
-- type of a table's field is invariant under both solvers.
local function asStrings<E>(list: { E }): { string }
    local copy: { string } = {}
    for _, member in list do
        table.insert(copy, tostring(member))
    end
    return copy
end

return asStrings
