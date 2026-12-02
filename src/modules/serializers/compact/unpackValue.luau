-- The value a buffer in the compact form of CompactFormat holds (packValue). Raises on anything
-- packValue cannot have written: an unknown version or tag, a buffer cut short or with bytes left
-- over, a string that is not valid UTF-8, a number that is not finite (in 4 bytes or in 8), a key
-- given twice, a reference to a string not seen.
-- The core turns that error into a refused load (Corrupt), never into a reset.
local CompactFormat = require("./CompactFormat")
local isFiniteNumber = require("../../../libraries/isFiniteNumber")

type Reader = { bytes: buffer, at: number, interned: { string } }

local function take(reader: Reader, size: number): number
    local at = reader.at
    if size < 0 or at + size > buffer.len(reader.bytes) then
        error("a compact value cut short", 0)
    end
    reader.at = at + size
    return at
end

local function readVarint(reader: Reader): number
    local value, scale = 0, 1
    while true do
        local byte = buffer.readu8(reader.bytes, take(reader, 1))
        value += (byte % 128) * scale
        if byte < 128 then
            break
        end
        scale *= 128
        if scale > CompactFormat.MAX_INTEGER then
            error("a compact varint too long", 0)
        end
    end
    return value
end

-- A count of elements, each at least one byte: never more than the bytes left.
local function readCount(reader: Reader, perItem: number): number
    local count = readVarint(reader)
    if count * perItem > buffer.len(reader.bytes) - reader.at then
        error("a compact count larger than the bytes left", 0)
    end
    return count
end

local function readToken(reader: Reader): string
    local token = readVarint(reader)
    if token % 2 == 1 then
        local text = reader.interned[(token - 1) / 2 + 1]
        if text == nil then
            error("a compact reference to a string not seen", 0)
        end
        return text
    end
    local size = token / 2
    local text = buffer.readstring(reader.bytes, take(reader, size), size)
    if utf8.len(text) == nil then
        error("a compact string that is not valid UTF-8", 0)
    end
    if size >= CompactFormat.INTERN_MIN_BYTES then
        table.insert(reader.interned, text)
    end
    return text
end

local function readValue(reader: Reader, depth: number): unknown
    if depth > CompactFormat.MAX_DEPTH then
        error(`a compact value nested deeper than {CompactFormat.MAX_DEPTH} tables`, 0)
    end
    local tag = buffer.readu8(reader.bytes, take(reader, 1))
    if tag >= CompactFormat.SMALL_BASE then
        return tag - CompactFormat.SMALL_BASE
    elseif tag == CompactFormat.FALSE or tag == CompactFormat.TRUE then
        return tag == CompactFormat.TRUE
    elseif tag == CompactFormat.POSITIVE then
        return readVarint(reader)
    elseif tag == CompactFormat.NEGATIVE then
        return -readVarint(reader)
    elseif tag == CompactFormat.FLOAT32 or tag == CompactFormat.FLOAT64 then
        local value = if tag == CompactFormat.FLOAT32
            then buffer.readf32(reader.bytes, take(reader, 4))
            else buffer.readf64(reader.bytes, take(reader, 8))
        if not isFiniteNumber(value) then
            error("a compact number that is not finite", 0)
        end
        return value
    elseif tag == CompactFormat.STRING then
        return readToken(reader)
    elseif tag == CompactFormat.ARRAY then
        local count = readCount(reader, 1)
        local items = table.create(count)
        for index = 1, count do
            items[index] = readValue(reader, depth + 1)
        end
        return items
    elseif tag == CompactFormat.MAP then
        local count = readCount(reader, 2)
        local fields: { [string]: unknown } = {}
        for _ = 1, count do
            local key = readToken(reader)
            if fields[key] ~= nil then
                error(`a compact map that gives the key "{key}" twice`, 0)
            end
            fields[key] = readValue(reader, depth + 1)
        end
        return fields
    elseif tag == CompactFormat.BUFFER then
        local size = readCount(reader, 1)
        local bytes = buffer.create(size)
        buffer.copy(bytes, 0, reader.bytes, take(reader, size), size)
        return bytes
    end
    error(`a compact tag {tag} that no version writes`, 0)
end

local function unpackValue(bytes: buffer): unknown
    local reader: Reader = { bytes = bytes, at = 0, interned = {} }
    local version = buffer.readu8(bytes, take(reader, 1))
    if version ~= CompactFormat.VERSION then
        error(`a compact value of version {version}, which this build does not read`, 0)
    end
    local value = readValue(reader, 0)
    if reader.at ~= buffer.len(bytes) then
        error("a compact value followed by bytes it does not use", 0)
    end
    return value
end

return unpackValue
