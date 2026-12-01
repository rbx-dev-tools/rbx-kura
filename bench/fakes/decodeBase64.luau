-- The bytes of standard base64 text (RFC 4648, with padding), the inverse of encodeBase64. Raises on
-- text that is not base64: a length that is not a multiple of 4, a character outside the alphabet,
-- or padding anywhere but at the end.
local ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

local VALUES: { [number]: number } = {}
for index = 1, #ALPHABET do
    VALUES[string.byte(ALPHABET, index)] = index - 1
end

local function decodeBase64(text: string): buffer
    local length = #text
    if length % 4 ~= 0 then
        error(`base64 text of {length} characters, not a multiple of 4`, 0)
    end
    local padding = if string.sub(text, -2) == "==" then 2 elseif string.sub(text, -1) == "=" then 1 else 0
    local out = buffer.create(length // 4 * 3 - padding)
    local at = 0
    for index = 1, length, 4 do
        local word = 0
        for slot = 0, 3 do
            local char = string.byte(text, index + slot)
            local value = VALUES[char]
            if value == nil then
                if char ~= string.byte("=") or index + slot <= length - padding then
                    error(`not a base64 character at {index + slot}`, 0)
                end
                value = 0
            end
            word = word * 64 + value
        end
        for slot = 0, 2 do
            if at < buffer.len(out) then
                buffer.writeu8(out, at, bit32.band(bit32.rshift(word, 16 - 8 * slot), 255))
                at += 1
            end
        end
    end
    return out
end

return decodeBase64
