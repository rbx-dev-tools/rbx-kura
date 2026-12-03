-- The path of the first field of a default that a value held before a change and no longer
-- holds after it (`level`, `options.sfx`), or nil: the sign of a `run` or an edit that built a
-- new table and did not carry the field over (requirement A2). Only fields of the default are
-- looked at, so removing an entry of a map or an element of an array is never reported.
local asTable = require("../../libraries/asTable")

local function findDroppedField(default: unknown, old: unknown, new: unknown): string?
    local shape, before, after = asTable(default), asTable(old), asTable(new)
    if shape == nil or before == nil or after == nil or shape[1] ~= nil then
        return nil
    end
    local names: { string } = {}
    for name in shape do
        if type(name) == "string" then
            table.insert(names, name)
        end
    end
    table.sort(names)
    for _, name in names do
        if before[name] ~= nil and after[name] == nil then
            return name
        end
        local inside = findDroppedField(shape[name], before[name], after[name])
        if inside ~= nil then
            return `{name}.{inside}`
        end
    end
    return nil
end

return findDroppedField
