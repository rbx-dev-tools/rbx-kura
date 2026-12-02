-- Packs a storable value into one buffer, in the compact form of CompactFormat: what the compact
-- serializer stores instead of the value. Pure Luau, so the same file runs in Roblox and in a Lune tool
-- (requirement S4). Raises on a value that is not storable (isStorable), so a refusal comes at the
-- edit (checkSlice encodes every new value).
local CompactFormat = require("./CompactFormat")
local LibraryTypes = require("../../../libraries/LibraryTypes")
local exhaustiveMatch = require("../../../libraries/exhaustiveMatch")
local isStorable = require("../../../libraries/isStorable")

type Writer = { bytes: buffer, at: number, interned: { [string]: number }, count: number }

local function reserve(writer: Writer, size: number)
    local needed = writer.at + size
    local capacity = buffer.len(writer.bytes)
    if needed > capacity then
        while capacity < needed do
            capacity *= 2
        end
        local grown = buffer.create(capacity)
        buffer.copy(grown, 0, writer.bytes, 0, writer.at)
        writer.bytes = grown
    end
end

local function writeByte(writer: Writer, byte: number)
    reserve(writer, 1)
    buffer.writeu8(writer.bytes, writer.at, byte)
    writer.at += 1
end

local function writeVarint(writer: Writer, value: number)
    while value >= 128 do
        writeByte(writer, 128 + value % 128)
        value = value // 128
    end
    writeByte(writer, value)
end

local function writeToken(writer: Writer, text: string)
    local index = writer.interned[text]
    if index ~= nil then
        writeVarint(writer, 2 * index + 1)
        return
    end
    writeVarint(writer, 2 * #text)
    reserve(writer, #text)
    buffer.writestring(writer.bytes, writer.at, text)
    writer.at += #text
    if #text >= CompactFormat.INTERN_MIN_BYTES then
        writer.interned[text] = writer.count
        writer.count += 1
    end
end

local function writeNumber(writer: Writer, value: number)
    local magnitude = math.abs(value)
    if value % 1 == 0 and magnitude <= CompactFormat.MAX_INTEGER and 1 / value ~= -math.huge then
        if value >= 0 and value < CompactFormat.SMALL_COUNT then
            writeByte(writer, CompactFormat.SMALL_BASE + value)
        else
            writeByte(writer, if value >= 0 then CompactFormat.POSITIVE else CompactFormat.NEGATIVE)
            writeVarint(writer, magnitude)
        end
        return
    end
    reserve(writer, 9)
    buffer.writef32(writer.bytes, writer.at + 1, value)
    if buffer.readf32(writer.bytes, writer.at + 1) == value then
        buffer.writeu8(writer.bytes, writer.at, CompactFormat.FLOAT32)
        writer.at += 5
    else
        buffer.writeu8(writer.bytes, writer.at, CompactFormat.FLOAT64)
        buffer.writef64(writer.bytes, writer.at + 1, value)
        writer.at += 9
    end
end

local function writeValue(writer: Writer, value: LibraryTypes.Storable, depth: number)
    if depth > CompactFormat.MAX_DEPTH then
        error(`a value nested deeper than {CompactFormat.MAX_DEPTH} tables`, 0)
    end
    if type(value) == "table" then
        if #value > 0 or next(value) == nil then
            writeByte(writer, CompactFormat.ARRAY)
            writeVarint(writer, #value)
            for index = 1, #value do
                writeValue(writer, value[index], depth + 1)
            end
        else
            local count = 0
            for _ in value do
                count += 1
            end
            writeByte(writer, CompactFormat.MAP)
            writeVarint(writer, count)
            for key, item in value do
                writeToken(writer, tostring(key))
                writeValue(writer, item, depth + 1)
            end
        end
    elseif type(value) == "number" then
        writeNumber(writer, value)
    elseif type(value) == "string" then
        writeByte(writer, CompactFormat.STRING)
        writeToken(writer, value)
    elseif type(value) == "boolean" then
        writeByte(writer, if value then CompactFormat.TRUE else CompactFormat.FALSE)
    elseif type(value) == "buffer" then
        writeByte(writer, CompactFormat.BUFFER)
        writeVarint(writer, buffer.len(value))
        reserve(writer, buffer.len(value))
        buffer.copy(writer.bytes, writer.at, value)
        writer.at += buffer.len(value)
    else
        exhaustiveMatch(value)
    end
end

local function packValue(value: unknown): buffer
    local storable, problem = isStorable(value)
    if not storable then
        error(`cannot pack {problem or "this value"}`, 0)
    end
    local writer: Writer = { bytes = buffer.create(CompactFormat.START_BYTES), at = 0, interned = {}, count = 0 }
    writeByte(writer, CompactFormat.VERSION)
    -- isStorable accepted it: it is one of the kinds of LibraryTypes.Storable.
    writeValue(writer, value :: LibraryTypes.Storable, 0)
    local packed = buffer.create(writer.at)
    buffer.copy(packed, 0, writer.bytes, 0, writer.at)
    return packed
end

return packValue
