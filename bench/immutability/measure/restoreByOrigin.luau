-- Option B's structural comparison by origin: every table of the changed copy that holds exactly
-- what the old table it was copied from holds (same keys, identical values once its own children
-- are restored) is replaced by that old table. Wherever the table moved, it gets its identity back.
-- Changes `value` in place (the operation's private copy).
local function restoreByOrigin(value: unknown, origins: { [unknown]: unknown }): unknown
    if type(value) ~= "table" then
        return value
    end
    -- The casts state what the checks proved: a table, and an origin that is the table it copies.
    local copy = value :: { [unknown]: unknown }
    local origin = origins[copy] :: { [unknown]: unknown }?
    local same = origin ~= nil
    for key, item in copy do
        local kept = restoreByOrigin(item, origins)
        if kept ~= item then
            copy[key] = kept
        end
        if same and (origin :: { [unknown]: unknown })[key] ~= kept then
            same = false
        end
    end
    if origin == nil or not same then
        return copy
    end
    for key in origin do
        if copy[key] == nil then
            return copy
        end
    end
    return origin
end

return restoreByOrigin
