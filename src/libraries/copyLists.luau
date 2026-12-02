-- A copy of a map of lists that shares no list with it: the unique ids an operation moved, by
-- valuable name, kept by a module while the game goes on.
local function copyLists(byName: { [string]: { string } }): { [string]: { string } }
    local copy: { [string]: { string } } = {}
    for name, list in byName do
        copy[name] = table.clone(list)
    end
    return copy
end

return copyLists
