-- Whether a value holds a buffer, at any depth. A buffer is the one mutable value a data store
-- keeps that table.freeze cannot freeze, so the core keeps buffers out of the live values it hands
-- out (docs/values.md, section 1). Each table is visited once, so a value that contains itself
-- ends the walk instead of overflowing the stack: the caller refuses the cycle (isStorable).
--
-- `known` holds tables frozen whole (`deepFrozen`) and already checked (design 19.4, `checkSlice`):
-- none of them holds a buffer, and none can have changed since, so the walk skips them.
local asTable = require("./asTable")

local function walk(value: unknown, seen: { [unknown]: boolean }, known: { [unknown]: number }?): boolean
    if type(value) == "buffer" then
        return true
    end
    local fields = asTable(value)
    if fields == nil or seen[fields] or (known ~= nil and known[fields] ~= nil) then
        return false
    end
    seen[fields] = true
    for key, item in fields do
        if walk(key, seen, known) or walk(item, seen, known) then
            return true
        end
    end
    return false
end

local function containsBuffer(value: unknown, known: { [unknown]: number }?): boolean
    return walk(value, {}, known)
end

return containsBuffer
