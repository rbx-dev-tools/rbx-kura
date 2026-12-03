-- The keys of the table a module returns, with what each is set to, in their order:
-- `return { a = f, b = g }` or `return table.freeze({ ... })`, one key per line as stylua writes
-- it. Empty when the module returns something else. Pure.
local function returnedKeys(source: string): { { key: string, value: string } }
    local keys: { { key: string, value: string } } = {}
    local returned = string.match(source, "\nreturn [%w_.]*%(?(%b{})")
    if returned == nil then
        return keys
    end
    for _, line in string.split(returned, "\n") do
        local key, value = string.match(line, "^    ([%w_]+) = (.-),?%s*$")
        if key ~= nil and value ~= nil then
            table.insert(keys, { key = key, value = value })
        end
    end
    return keys
end

return returnedKeys
