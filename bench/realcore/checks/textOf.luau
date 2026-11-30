-- A field of an event as a text: a string as it is, a list of strings joined by commas (an empty
-- list is the empty text), a number or a boolean printed, and "-" when the field is absent.
local CoreRunTypes = require("../CoreRunTypes")
local asTable = require("../../../src/libraries/asTable")

local function textOf(fields: CoreRunTypes.Fields, name: string): string
    local value = fields[name]
    if type(value) == "string" then
        return value
    elseif type(value) == "number" or type(value) == "boolean" then
        return tostring(value)
    end
    local list = asTable(value)
    if list == nil then
        return "-"
    end
    local parts: { string } = {}
    for _, item in list do
        table.insert(parts, tostring(item))
    end
    return table.concat(parts, ",")
end

return textOf
