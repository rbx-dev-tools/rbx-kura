-- EncodingService:CompressBuffer(bytes, Enum.CompressionAlgorithm.Zstd, level) as the fakes emulate
-- it in Lune. Lune's zstd writes a frame with a window descriptor and no content size; Roblox
-- writes a single-segment frame that declares its content size (seen in the frames HttpService
-- writes for a buffer, docs/values.md). The blocks are Lune's, at the same level; the header is
-- rewritten the way Roblox writes it, so the length is Roblox's whenever the blocks are.
local DataStoreFormat = require("./DataStoreFormat")
local readFrameHeader = require("./readFrameHeader")
local serde = require("@lune/serde")

local function sizeField(size: number): (number, string)
    if size < 256 then
        return 0, string.char(size)
    elseif size < 65536 + 256 then
        return 1, string.pack("<I2", size - 256)
    elseif size < 2 ^ 32 then
        return 2, string.pack("<I4", size)
    end
    return 3, string.pack("<I8", size)
end

local function compressZstd(bytes: buffer, level: number): buffer
    local frame = serde.compress("zstd", buffer.tostring(bytes), level)
    local header = readFrameHeader(frame)
    assert(header ~= nil, "Lune's zstd wrote a frame this code cannot read")
    local flag, field = sizeField(buffer.len(bytes))
    local descriptor = bit32.bor(bit32.lshift(flag, 6), 0x20, if header.checksum then 0x04 else 0)
    return buffer.fromstring(
        DataStoreFormat.ZSTD_MAGIC .. string.char(descriptor) .. field .. string.sub(frame, header.length + 1)
    )
end

return compressZstd
