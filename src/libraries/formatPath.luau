-- The path of a value inside a table, from the keys between it and the root, deepest first, as a
-- walk collects them on its way back: `{ "name", 3, "items" }` gives `items[3].name`. An empty
-- trail gives "".
local function formatPath(trail: { unknown }): string
    local path = ""
    for index = #trail, 1, -1 do
        local key = trail[index]
        if type(key) == "number" then
            path ..= `[{key}]`
        else
            path ..= if path == "" then tostring(key) else `.{tostring(key)}`
        end
    end
    return path
end

return formatPath
