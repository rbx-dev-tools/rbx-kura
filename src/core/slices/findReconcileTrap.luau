-- The path of a table of a slice's default that `reconcile` would likely refill after the player
-- lost part of it (requirement A2), or nil: a nested table that is not empty, not an array, and
-- whose values are all booleans or all numbers, such as `owned = { starter = true }`. With a deep
-- fill, the item the player sold or lost is back at the next load. The root of the default is not
-- looked at: it is the slice itself, filled field by field with or without the option.
local asTable = require("../../libraries/asTable")

local find: (value: unknown, path: string?) -> string?

local function uniform(fields: { [unknown]: unknown }): boolean
    local kind: string? = nil
    for _, part in fields do
        local this = type(part)
        if (this ~= "boolean" and this ~= "number") or (kind ~= nil and kind ~= this) then
            return false
        end
        kind = this
    end
    return kind ~= nil
end

function find(value: unknown, path: string?): string?
    local fields = asTable(value)
    if fields == nil or fields[1] ~= nil then
        return nil
    end
    if path ~= nil and uniform(fields) then
        return path
    end
    for name, part in fields do
        if type(name) == "string" then
            local found = find(part, if path == nil then name else `{path}.{name}`)
            if found ~= nil then
                return found
            end
        end
    end
    return nil
end

local function findReconcileTrap(default: unknown): string?
    return find(default, nil)
end

return findReconcileTrap
