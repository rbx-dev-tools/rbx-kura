-- The length of a table that is a plain array: keys 1 to n and nothing else. Raises otherwise,
-- naming `what`, so a decoder refuses a malformed stored value and an encoder a malformed one.
local function arrayLength(items: { [unknown]: unknown }, what: string): number
    local length = #items
    local count = 0
    for key in items do
        if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > length then
            error(`{what}: expected an array, got a table with the key {tostring(key)}`, 0)
        end
        count += 1
    end
    if count ~= length then
        error(`{what}: expected an array, got one with holes`, 0)
    end
    return length
end

return arrayLength
