-- A deep copy that remembers, for each table it makes, the old table it copies (design 19.2). With
-- it, restoreByOrigin gives sharing back to a table that moved (a swap, a removal that shifts an
-- array), where a positional comparison compares it with whatever now sits at its old slot.
--
-- The copy of the writing mode "copy": what `run` and `edit` get to change in place. Measured by
-- the immutability study (docs/immutability.md, option B-origin), which runs this very file.
local function copyWithOrigins(value: unknown, origins: { [unknown]: unknown }): unknown
    if type(value) == "buffer" then
        -- A buffer is changed in place like a table: the copy gets bytes of its own, or a write
        -- through it would change the old value too.
        local bytes = buffer.create(buffer.len(value))
        buffer.copy(bytes, 0, value)
        origins[bytes] = value
        return bytes
    elseif type(value) ~= "table" then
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
