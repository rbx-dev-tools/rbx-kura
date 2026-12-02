-- What a page shows of a fixture: the lines between the opening and the closing line
-- (`DocsFormat`), with the indent they share removed, a line that says how it is shown replaced by
-- that text, and no blank line at either end. Nil when the fixture has no opening line.
--
-- With `piece`, only the lines of that piece: the lines between `--- piece <name>` and
-- `--- end piece`, inside the shown part. A piece lets a page show the few lines a step adds while
-- the fixture stays the whole script, run and analysed as one. Nil when the piece is not there.
-- The lines that open and close a piece are never shown.
local DocsFormat = require("./DocsFormat")

local function shownSource(fixture: string, piece: string?): string?
    local lines: { string } = {}
    local inside, opened = false, false
    local current: string? = nil
    for _, line in string.split((string.gsub(fixture, "\r\n", "\n")), "\n") do
        local bare = string.match(line, "^%s*(.-)%s*$") or line
        local named = if string.sub(bare, 1, #DocsFormat.PIECE) == DocsFormat.PIECE
            then string.sub(bare, #DocsFormat.PIECE + 1)
            else nil
        if bare == DocsFormat.OPEN then
            inside = true
            opened = opened or piece == nil
        elseif bare == DocsFormat.CLOSE then
            inside = false
        elseif named ~= nil then
            current = named
            opened = opened or (inside and named == piece)
        elseif bare == DocsFormat.PIECE_END then
            current = nil
        elseif inside and (piece == nil or current == piece) then
            local at = string.find(line, DocsFormat.SHOWN_AS, 1, true)
            if at ~= nil then
                local indent = string.match(line, "^%s*") or ""
                table.insert(lines, indent .. string.sub(line, at + #DocsFormat.SHOWN_AS))
            else
                table.insert(lines, line)
            end
        end
    end
    if not opened then
        return nil
    end
    while lines[1] == "" do
        table.remove(lines, 1)
    end
    while lines[#lines] == "" do
        table.remove(lines)
    end
    local shared = math.huge
    for _, line in lines do
        if line ~= "" then
            shared = math.min(shared, #(string.match(line, "^ *") or ""))
        end
    end
    for index, line in lines do
        if line ~= "" then
            lines[index] = string.sub(line, shared + 1)
        end
    end
    return table.concat(lines, "\n")
end

return shownSource
