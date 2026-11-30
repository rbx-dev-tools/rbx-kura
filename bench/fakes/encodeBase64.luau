-- The bytes of a buffer in standard base64 (RFC 4648, with padding), as a data store writes a
-- buffer in the JSON it keeps.
local ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

local function encodeBase64(bytes: buffer): string
    local length = buffer.len(bytes)
    local out = buffer.create(4 * math.ceil(length / 3))
    local at = 0
    for index = 0, length - 1, 3 do
        local left = length - index
        local a = buffer.readu8(bytes, index)
        local b = if left > 1 then buffer.readu8(bytes, index + 1) else 0
        local c = if left > 2 then buffer.readu8(bytes, index + 2) else 0
        local word = bit32.bor(bit32.lshift(a, 16), bit32.lshift(b, 8), c)
        for slot = 0, 3 do
            local sextet = bit32.band(bit32.rshift(word, 18 - 6 * slot), 63)
            local char = if slot <= left then string.byte(ALPHABET, sextet + 1) else string.byte("=")
            buffer.writeu8(out, at + slot, char)
        end
        at += 4
    end
    return buffer.tostring(out)
end

return encodeBase64
