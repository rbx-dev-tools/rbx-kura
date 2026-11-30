-- Adds to a stored value the named fields it lacks, from the default (requirement A2). Returns a
-- new value: the stored one is not changed. Fields the default lacks are kept, arrays are left as
-- they are, and a value that is not a table is returned untouched.
local asTable = require("../../libraries/asTable")
local deepCopy = require("../../libraries/deepCopy")

local function fillFromDefault(value: unknown, default: unknown): unknown
    local shape, fields = asTable(default), asTable(value)
    if shape == nil or fields == nil or shape[1] ~= nil then
        return value
    end
    local filled: { [unknown]: unknown } = table.clone(fields)
    for name, part in shape do
        if type(name) == "string" then
            if filled[name] == nil then
                filled[name] = deepCopy(part)
            else
                filled[name] = fillFromDefault(filled[name], part)
            end
        end
    end
    return filled
end

return fillFromDefault
