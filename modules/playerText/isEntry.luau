-- Whether a value is an entry of player text as `makeEntry` builds it: exactly a string of valid
-- UTF-8 and the user id of its author. For the `validate` of a slice that stores entries.
local Kura = require("./roblox_packages/Kura")
local asTable = Kura.internal.asTable

local function isEntry(value: unknown): boolean
    local fields = asTable(value)
    if fields == nil then
        return false
    end
    for key in fields do
        if key ~= "text" and key ~= "author" then
            return false
        end
    end
    local text, author = fields.text, fields.author
    return type(text) == "string"
        and utf8.len(text) ~= nil
        and type(author) == "number"
        and author % 1 == 0
        and author >= 1
end

return isEntry
