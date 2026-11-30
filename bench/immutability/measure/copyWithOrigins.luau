-- A deep copy that remembers, for each table it makes, the old table it copies. With it,
-- restoreByOrigin gives sharing back to a table that moved (a swap, a removal that shifts an
-- array), where the positional restoreSharing compares it with whatever now sits at its old slot.
local function copyWithOrigins(value: unknown, origins: { [unknown]: unknown }): unknown
    if type(value) ~= "table" then
        return value
    end
    local copy: { [unknown]: unknown } = {}
    -- The cast states what the check above proved.
    for key, item in value :: { [unknown]: unknown } do
        copy[key] = copyWithOrigins(item, origins)
    end
    origins[copy] = value
    return copy
end

return copyWithOrigins
