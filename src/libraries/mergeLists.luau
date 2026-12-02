-- Every text of the lists of a map, in one sorted list: the unique ids an operation moved, by
-- valuable name, as a module that carries them from one record to another compares them.
local function mergeLists(byName: { [string]: { string } }): { string }
    local merged: { string } = {}
    for _, list in byName do
        table.move(list, 1, #list, #merged + 1, merged)
    end
    table.sort(merged)
    return merged
end

return mergeLists
