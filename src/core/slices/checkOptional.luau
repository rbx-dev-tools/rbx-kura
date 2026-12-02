-- Checks the `optional` list of a slice declaration (requirement A21, design 29.6) and answers it
-- as a set of paths. A name is a field the default cannot hold, because its type is optional
-- (`lastDaily: number?`): "lastDaily", or "pet.nickname" for a field of a nested record. Raises
-- on what cannot be right: a name that is not a string, one the default already holds (the list
-- would say nothing), one whose parent record the default lacks (the path could never match).
local asTable = require("../../libraries/asTable")

local function holds(default: unknown, path: string): boolean
    local value = default
    for name in string.gmatch(path, "[^%.]+") do
        local fields = asTable(value)
        if fields == nil or fields[1] ~= nil or fields[name] == nil then
            return false
        end
        value = fields[name]
    end
    return true
end

local function checkOptional(key: string, default: unknown, names: { string }?): { [string]: boolean }
    local set: { [string]: boolean } = {}
    if names == nil then
        return set
    end
    for _, name in names do
        if type(name) ~= "string" or name == "" then
            error(`the slice "{key}" lists an optional field that is not a name: {tostring(name)}`, 0)
        elseif holds(default, name) then
            error(`the slice "{key}" lists "{name}" as optional, but its default already holds it`, 0)
        end
        local parent = string.match(name, "^(.+)%.[^%.]+$")
        if parent ~= nil and not holds(default, parent) then
            error(`the slice "{key}" lists "{name}" as optional, but its default has no record "{parent}"`, 0)
        end
        set[name] = true
    end
    return set
end

return checkOptional
