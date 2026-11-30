-- Which zstd levels of EncodingService:CompressBuffer give the frame HttpService:JSONEncode wrote
-- for `bytes`: byte for byte, or the same blocks under another frame header.
local BufferTypes = require("./BufferTypes")
local ConformanceTypes = require("../ConformanceTypes")
local readFrameHeader = require("../../fakes/readFrameHeader")

local function blocksOf(frame: string): string?
    local header = readFrameHeader(frame)
    return if header then string.sub(frame, header.length + 1) else nil
end

local function matchLevels(
    encoding: ConformanceTypes.Encoding,
    bytes: buffer,
    written: string,
    levels: { number }
): BufferTypes.LevelMatch
    local match: BufferTypes.LevelMatch = { exact = {}, sameBlocks = {}, refused = {} }
    local writtenBlocks = blocksOf(written)
    for _, level in levels do
        local ok, frame = pcall(encoding.compressZstd, bytes, level)
        if not ok or type(frame) ~= "buffer" then
            table.insert(match.refused, level)
            continue
        end
        local text = buffer.tostring(frame)
        if text == written then
            table.insert(match.exact, level)
        elseif writtenBlocks ~= nil and blocksOf(text) == writtenBlocks then
            table.insert(match.sameBlocks, level)
        end
    end
    return match
end

return matchLevels
