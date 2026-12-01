-- The structural comparison by origin of the writing mode "copy" (design 19.2): every table of the
-- changed copy that holds exactly what the old table it was copied from holds (same keys, identical
-- values once its own children are restored) is replaced by that old table. Wherever the table
-- moved, it gets its identity back, so identity again means "not changed" for the totals cache, the
-- check of new tables and the listeners. A buffer copy that holds the bytes of its origin is
-- replaced by it too. Returns the old root itself when nothing changed (design 20.5). Changes
-- `value` in place: it is the operation's private copy.
--
-- A frozen table is never one of the copies (they are made unfrozen and handed to the game only):
-- it is a table of an old value the game put back, returned as it is and never written into. A
-- result that holds a cycle is walked once per table, and a table met again inside itself is kept
-- as it is: the check of the slice refuses the cycle afterwards.
-- Measured by the immutability study (docs/immutability.md, option B-origin), which runs this file.
local restore: (value: unknown, origins: { [unknown]: unknown }, seen: { [unknown]: unknown }) -> unknown

function restore(value: unknown, origins: { [unknown]: unknown }, seen: { [unknown]: unknown }): unknown
    if type(value) == "buffer" then
        local origin = origins[value]
        if type(origin) == "buffer" and buffer.tostring(origin) == buffer.tostring(value) then
            return origin
        end
        return value
    elseif type(value) ~= "table" then
        return value
    end
    -- The casts state what the checks proved: a table, and an origin that is the table it copies.
    local copy = value :: { [unknown]: unknown }
    if table.isfrozen(copy) then
        return copy
    end
    local known = seen[copy]
    if known ~= nil then
        return known
    end
    -- Until its children are restored, a table met again inside itself stays the copy.
    seen[copy] = copy
    local origin = origins[copy] :: { [unknown]: unknown }?
    local same = origin ~= nil
    for key, item in copy do
        local kept = restore(item, origins, seen)
        if kept ~= item then
            copy[key] = kept
        end
        if same and (origin :: { [unknown]: unknown })[key] ~= kept then
            same = false
        end
    end
    if origin ~= nil and same then
        for key in origin do
            if copy[key] == nil then
                same = false
                break
            end
        end
    end
    local result: unknown = if origin ~= nil and same then origin else copy
    seen[copy] = result
    return result
end

local function restoreByOrigin(value: unknown, origins: { [unknown]: unknown }): unknown
    return restore(value, origins, {})
end

return restoreByOrigin
