-- Where a value read lost something of the value written (requirement A35): every field written
-- must be read with its value, every element of an array written at its place, and an array no
-- longer than written; a field the read has beyond them is what a later default added, and is
-- allowed. Nil when nothing is lost, else the path and what differs. Pure.
local asTable = require("../../src/libraries/asTable")

local function findLost(written: unknown, read: unknown, path: string?): string?
    local at = path or "value"
    local fields = asTable(written)
    if fields == nil then
        return if written == read then nil else `{at}: wrote {tostring(written)}, read {tostring(read)}`
    end
    local got = asTable(read)
    if got == nil then
        return `{at}: wrote a table, read {tostring(read)}`
    elseif fields[1] ~= nil and #got ~= #fields then
        return `{at}: wrote {#fields} elements, read {#got}`
    end
    for key, part in fields do
        local lost = findLost(part, got[key], `{at}.{tostring(key)}`)
        if lost ~= nil then
            return lost
        end
    end
    return nil
end

return findLost
