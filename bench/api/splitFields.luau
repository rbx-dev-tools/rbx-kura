-- The members of a table type written on one line (`normalizeType`): `{ a: T, b: (x) -> y }`
-- gives the name and the type of each, in their order. Nil when the type is not one table: a
-- union, an alias, an intersection. Brackets, generics and strings are skipped, and the `>` of an
-- arrow `->` closes nothing. Pure.
local function splitFields(body: string): { { name: string, type: string } }?
    if string.sub(body, 1, 1) ~= "{" or string.sub(body, -1) ~= "}" then
        return nil
    end
    local parts: { string } = {}
    local depth, start = 0, 2
    local quote: string? = nil
    for index = 1, #body do
        local char = string.sub(body, index, index)
        if quote ~= nil then
            if char == quote then
                quote = nil
            end
        elseif char == '"' or char == "'" then
            quote = char
        elseif char == "{" or char == "(" or char == "<" or char == "[" then
            depth += 1
        elseif
            char == "}"
            or char == ")"
            or char == "]"
            or (char == ">" and string.sub(body, index - 1, index - 1) ~= "-")
        then
            depth -= 1
            if depth == 0 and index ~= #body then
                -- The first table closes before the end: `{ ... } & { ... }` or `{ ... } | nil`.
                return nil
            end
        elseif char == "," and depth == 1 then
            table.insert(parts, string.sub(body, start, index - 1))
            start = index + 1
        end
    end
    table.insert(parts, string.sub(body, start, #body - 1))
    local fields: { { name: string, type: string } } = {}
    for _, part in parts do
        local text = string.match(part, "^%s*(.-)%s*$") or part
        local key, kind = string.match(text, "^([%w_]+%??)%s*:%s*(.+)$")
        if key == nil then
            key, kind = string.match(text, "^(%[[^%]]+%])%s*:%s*(.+)$")
        end
        if key ~= nil and kind ~= nil then
            table.insert(fields, { name = key, type = kind })
        elseif text ~= "" then
            table.insert(fields, { name = text, type = "" })
        end
    end
    return fields
end

return splitFields
