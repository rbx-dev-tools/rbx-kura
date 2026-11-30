-- The keys of a dictionary, sorted, so a choice among them depends on the seed and on nothing else.
local function sortedKeys<K, V>(dictionary: { [K]: V }): { K }
    local keys: { K } = {}
    for key in dictionary do
        table.insert(keys, key)
    end
    table.sort(keys)
    return keys
end

return sortedKeys
