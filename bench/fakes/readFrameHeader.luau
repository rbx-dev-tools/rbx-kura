-- The header of a zstd frame (RFC 8878, section 3.1.1): how many bytes it takes, the content size
-- it declares, and its flags. Returns nil when the bytes do not start with a zstd frame.
local DataStoreFormat = require("./DataStoreFormat")
local DataStoreTypes = require("./DataStoreTypes")

-- Bytes of the content size field, by its flag, when the frame is a single segment and when not.
local SIZE_BYTES_SINGLE = { 1, 2, 4, 8 }
local SIZE_BYTES_WINDOWED = { 0, 2, 4, 8 }
local DICTIONARY_BYTES = { 0, 1, 2, 4 }

local function readFrameHeader(frame: string): DataStoreTypes.FrameHeader?
    if #frame < 6 or string.sub(frame, 1, 4) ~= DataStoreFormat.ZSTD_MAGIC then
        return nil
    end
    local descriptor = string.byte(frame, 5)
    local singleSegment = bit32.btest(descriptor, 0x20)
    local sizeFlag = bit32.rshift(descriptor, 6)
    local sizeBytes = if singleSegment then SIZE_BYTES_SINGLE[sizeFlag + 1] else SIZE_BYTES_WINDOWED[sizeFlag + 1]
    local at = 6 + (if singleSegment then 0 else 1) + DICTIONARY_BYTES[bit32.band(descriptor, 3) + 1]
    if #frame < at - 1 + sizeBytes then
        return nil
    end
    local contentSize: number? = nil
    if sizeBytes > 0 then
        local size = 0
        for index = sizeBytes - 1, 0, -1 do
            size = size * 256 + string.byte(frame, at + index)
        end
        contentSize = if sizeBytes == 2 then size + 256 else size
    end
    return {
        length = at - 1 + sizeBytes,
        descriptor = descriptor,
        singleSegment = singleSegment,
        checksum = bit32.btest(descriptor, 0x04),
        contentSize = contentSize,
    }
end

return readFrameHeader
