-- The text keys of a dictionary, sorted: an order that depends on the keys alone, so a pure
-- function walks a map the same way at every run.
local function sortedKeys<V>(dictionary: { [string]: V }): { string }
    local keys: { string } = {}
    for key in dictionary do
        table.insert(keys, key)
    end
    table.sort(keys)
    return keys
end

return sortedKeys
