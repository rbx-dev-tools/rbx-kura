-- The bytes of a buffer in standard base64 (RFC 4648, with `=` padding), for a text format that
-- has no form for bytes: the snapshot files of the testing entry write a buffer so (design 30.8).
-- Pure Luau, so it runs in Lune and in Roblox alike.
local LibraryFormat = require("./LibraryFormat")

local function encodeBase64(bytes: buffer): string
    local alphabet = LibraryFormat.BASE64_ALPHABET
    local length = buffer.len(bytes)
    local out: { string } = {}
    for start = 0, length - 1, 3 do
        local count = math.min(3, length - start)
        local word = bit32.lshift(buffer.readu8(bytes, start), 16)
        if count > 1 then
            word += bit32.lshift(buffer.readu8(bytes, start + 1), 8)
        end
        if count > 2 then
            word += buffer.readu8(bytes, start + 2)
        end
        for position = 0, 3 do
            if position <= count then
                local index = bit32.band(bit32.rshift(word, 18 - 6 * position), 63) + 1
                table.insert(out, string.sub(alphabet, index, index))
            else
                table.insert(out, "=")
            end
        end
    end
    return table.concat(out)
end

return encodeBase64
