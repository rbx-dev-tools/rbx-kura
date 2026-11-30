-- `length` bytes of one content of BufferFormat.KINDS, the same on every runtime. A content is a
-- stream: the bytes of a shorter one are the start of a longer one.
local BufferFormat = require("./BufferFormat")

-- Marsaglia's xorshift128: 32-bit words, statistically strong enough that zstd finds nothing.
local function createWords(seed: number): () -> number
    local x, y, z, w = seed, 362436069, 521288629, 88675123
    return function(): number
        local t = bit32.bxor(x, bit32.lshift(x, 11))
        x, y, z = y, z, w
        w = bit32.bxor(w, bit32.rshift(w, 19), t, bit32.rshift(t, 8))
        return w
    end
end

local function makeContent(kind: string, length: number): buffer
    local bytes = buffer.create(length)
    if kind == "repetitive" then
        local text = BufferFormat.REPEATED_TEXT
        for at = 0, length - 1, #text do
            buffer.writestring(bytes, at, text, math.min(#text, length - at))
        end
    elseif kind == "random" then
        local nextWord = createWords(123456789)
        for at = 0, length - 1, 4 do
            local word = nextWord()
            for slot = 0, math.min(3, length - at - 1) do
                buffer.writeu8(bytes, at + slot, bit32.extract(word, 8 * slot, 8))
            end
        end
    elseif kind == "packed" then
        -- An inventory as a game packs it: id, kind, level, count, experience, time got, flags.
        local size = BufferFormat.PACKED_RECORD_BYTES
        local records = buffer.create(math.ceil(length / size) * size)
        local nextWord = createWords(987654321)
        for index = 0, buffer.len(records) // size - 1 do
            local word, at = nextWord(), index * size
            local level = 1 + word % 60
            buffer.writeu32(records, at, 1_000_000 + index)
            buffer.writeu8(records, at + 4, bit32.extract(word, 8, 4))
            buffer.writeu8(records, at + 5, level)
            buffer.writeu16(records, at + 6, if bit32.extract(word, 12, 3) == 0 then word % 1000 else word % 10)
            buffer.writef32(records, at + 8, level * 100 + bit32.extract(word, 16, 7))
            buffer.writeu32(records, at + 12, 1_700_000_000 + index * 37 + bit32.extract(word, 23, 5))
            buffer.writeu8(records, at + 16, bit32.extract(word, 28, 2))
        end
        buffer.copy(bytes, 0, records, 0, length)
    end
    return bytes
end

return makeContent
