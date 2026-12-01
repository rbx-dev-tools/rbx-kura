-- The structural comparison by origin of the writing mode "copy" (design 19.2): every table of the
-- changed copy that holds exactly what the old table it was copied from holds (same keys, identical
-- values once its own children are restored) is replaced by that old table. Wherever the table
-- moved, it gets its identity back, so identity again means "not changed" for the totals cache, the
-- check of new tables and the listeners. Returns the old root itself when nothing changed (design
-- 20.5). Changes `value` in place: it is the operation's private copy.
--
-- A frozen table is never one of the copies (they are made unfrozen and handed to the game only):
-- it is a table of an old value the game put back, returned as it is and never written into.
-- Measured by the immutability study (docs/immutability.md, option B-origin), which runs this file.
local function restoreByOrigin(value: unknown, origins: { [unknown]: unknown }): unknown
    if type(value) ~= "table" then
        return value
    end
    -- The casts state what the checks proved: a table, and an origin that is the table it copies.
    local copy = value :: { [unknown]: unknown }
    if table.isfrozen(copy) then
        return copy
    end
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
