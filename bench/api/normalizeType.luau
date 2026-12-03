-- A type as one line: the comments of each line removed, the spaces collapsed, no space inside
-- brackets, and no comma before a closing brace. So the snapshot changes when a type changes, not
-- when a comment or the layout does. Pure.
local function withoutComment(line: string): string
    local quote: string? = nil
    for index = 1, #line do
        local char = string.sub(line, index, index)
        if quote ~= nil then
            if char == quote then
                quote = nil
            end
        elseif char == '"' or char == "'" then
            quote = char
        elseif char == "-" and string.sub(line, index + 1, index + 1) == "-" then
            return string.sub(line, 1, index - 1)
        end
    end
    return line
end

local function normalizeType(text: string): string
    local lines: { string } = {}
    for _, line in string.split(text, "\n") do
        table.insert(lines, withoutComment(line))
    end
    local flat = string.gsub(table.concat(lines, " "), "%s+", " ")
    flat = string.gsub(flat, "([{(%[]) ", "%1")
    flat = string.gsub(flat, " ([})%]])", "%1")
    flat = string.gsub(flat, ",([})%]])", "%1")
    return (string.match(flat, "^%s*(.-)%s*$") or flat)
end

return normalizeType
