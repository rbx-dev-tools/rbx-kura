-- EncodingService:CompressBuffer(bytes, Enum.CompressionAlgorithm.Zstd, level) as the fakes emulate
-- it in Lune. The blocks are Lune's, at the same level; the frame around them is rewritten the way
-- Roblox writes it, measured on the real engine by the conformance case `storesBuffers` (run
-- gh-46513061746-1, docs/values.md):
--
-- - Lune writes a window descriptor and no content size; Roblox declares the content size, as a
--   single segment when the content fits in the window (512 KiB at level 1) and after the window
--   descriptor when it does not.
-- - Lune streams, and ends a frame of more than one block with an empty last block; Roblox does
--   not, so that block is dropped and the block before it marked last.
--
-- The length is then Roblox's whenever the blocks are: at level 1, for every content measured below
-- 16 KiB and above 256 KiB. Between the two Roblox tunes zstd to the size it is told and Lune
-- cannot, so the blocks of data that compresses partly differ by a fraction of a percent.
local DataStoreFormat = require("./DataStoreFormat")
local readFrameHeader = require("./readFrameHeader")
local serde = require("@lune/serde")

-- The flag and the field of a content size (RFC 8878, 3.1.1.1.4).
local function sizeField(size: number, singleSegment: boolean): (number, string)
    if size < 256 and singleSegment then
        return 0, string.char(size)
    elseif size < 65536 + 256 then
        return 1, string.pack("<I2", size - 256)
    elseif size < 2 ^ 32 then
        return 2, string.pack("<I4", size)
    end
    return 3, string.pack("<I8", size)
end

-- The window a window descriptor byte allows, in bytes (RFC 8878, 3.1.1.1.2).
local function windowBytes(descriptor: number): number
    local exponent = bit32.rshift(descriptor, 3)
    local base = 2 ^ (10 + exponent)
    return base + base / 8 * bit32.band(descriptor, 7)
end

-- The blocks of a frame, without an empty raw block at the end (RFC 8878, 3.1.1.2).
local function dropEmptyLastBlock(blocks: string): string
    local at = 1
    local previous: number? = nil
    while at + 2 <= #blocks do
        local header = string.byte(blocks, at) + 256 * string.byte(blocks, at + 1) + 65536 * string.byte(blocks, at + 2)
        local last, kind, size = bit32.btest(header, 1), bit32.extract(header, 1, 2), bit32.rshift(header, 3)
        if last then
            if header == 1 and previous ~= nil then
                local before = string.byte(blocks, previous)
                return string.sub(blocks, 1, previous - 1)
                    .. string.char(bit32.bor(before, 1))
                    .. string.sub(blocks, previous + 1, at - 1)
                    .. string.sub(blocks, at + 3)
            end
            return blocks
        end
        previous = at
        at += 3 + (if kind == 1 then 1 else size)
    end
    return blocks
end

local function compressZstd(bytes: buffer, level: number): buffer
    local frame = serde.compress("zstd", buffer.tostring(bytes), level)
    local header = readFrameHeader(frame)
    assert(header ~= nil, "Lune's zstd wrote a frame this code cannot read")
    local size = buffer.len(bytes)
    local window = if header.singleSegment then nil else string.byte(frame, 6)
    local singleSegment = window == nil or size <= windowBytes(window)
    local flag, field = sizeField(size, singleSegment)
    local descriptor =
        bit32.bor(bit32.lshift(flag, 6), if singleSegment then 0x20 else 0, if header.checksum then 0x04 else 0)
    local windowField = if singleSegment or window == nil then "" else string.char(window)
    return buffer.fromstring(
        DataStoreFormat.ZSTD_MAGIC
            .. string.char(descriptor)
            .. windowField
            .. field
            .. dropEmptyLastBlock(string.sub(frame, header.length + 1))
    )
end

return compressZstd
