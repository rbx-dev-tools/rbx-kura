-- The path of the first field of a default that a value lacks inside a table it holds
-- (`audio.sfx`), or nil (requirement A2): what a load fills with `reconcile` and not without it.
-- It looks where `fillFromDefault` fills, so never into an array. Names are walked in order, so
-- the same value always gives the same path.
local asTable = require("../../libraries/asTable")

local function findMissingField(value: unknown, default: unknown): string?
    local shape, fields = asTable(default), asTable(value)
    if shape == nil or fields == nil or shape[1] ~= nil or fields[1] ~= nil then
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
        if fields[name] == nil then
            return name
        end
        local inside = findMissingField(fields[name], shape[name])
        if inside ~= nil then
            return `{name}.{inside}`
        end
    end
    return nil
end

return findMissingField
