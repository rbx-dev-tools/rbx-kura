-- Adds to a stored value the named fields it lacks, from the default (requirement A2). Returns a
-- new value: the stored one is not changed. Fields the default lacks are kept, arrays are left as
-- they are, and a value that is not a table is returned untouched.
--
-- A field the value lacks gets a deep copy of its default. A field the value holds is filled
-- inside only when `deep` is true, the slice option `reconcile`: a deep fill gives back what a
-- player lost, an item of `{ owned = { starter = true } }` sold and back at the next load.
local asTable = require("../../libraries/asTable")
local deepCopy = require("../../libraries/deepCopy")

local function fillFromDefault(value: unknown, default: unknown, deep: boolean): unknown
    local shape, fields = asTable(default), asTable(value)
    if shape == nil or fields == nil or shape[1] ~= nil then
        return value
    end
    local filled: { [unknown]: unknown } = table.clone(fields)
    for name, part in shape do
        if type(name) == "string" then
            if filled[name] == nil then
                filled[name] = deepCopy(part)
            elseif deep then
                filled[name] = fillFromDefault(filled[name], part, true)
            end
        end
    end
    return filled
end

return fillFromDefault
