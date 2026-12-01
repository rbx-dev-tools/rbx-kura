-- The bytes a standard base64 text holds (RFC 4648, with `=` padding), as `encodeBase64` writes
-- them; nil when the text is not such a form: a length that is not a multiple of four, a letter
-- out of the alphabet, padding anywhere but at the end.
local LibraryFormat = require("./LibraryFormat")

local VALUES: { [string]: number } = {}
for index = 1, #LibraryFormat.BASE64_ALPHABET do
    VALUES[string.sub(LibraryFormat.BASE64_ALPHABET, index, index)] = index - 1
end
table.freeze(VALUES)

local function decodeBase64(text: string): buffer?
    local length = #text
    if length % 4 ~= 0 then
        return nil
    end
    local padding = if string.sub(text, -2) == "==" then 2 elseif string.sub(text, -1) == "=" then 1 else 0
    local bytes = buffer.create(length // 4 * 3 - padding)
    local written = 0
    for start = 1, length, 4 do
        local word = 0
        local letters = 4
        for position = 0, 3 do
            local letter = string.sub(text, start + position, start + position)
            local value = VALUES[letter]
            if value == nil then
                if letter ~= "=" or start + 3 ~= length or position < 4 - padding then
                    return nil
                end
                value = 0
                letters -= 1
            end
            word = bit32.bor(bit32.lshift(word, 6), value)
        end
        for position = 0, letters - 2 do
            buffer.writeu8(bytes, written, bit32.band(bit32.rshift(word, 16 - 8 * position), 255))
            written += 1
        end
    end
    return bytes
end

return decodeBase64
