-- A buffer as HttpService:JSONEncode writes it, given the zstd compressor to use: its zstd frame in
-- base64 under `zbase64` when the frame is at least DataStoreFormat.ZSTD_MIN_GAIN bytes shorter
-- than the bytes, and the bytes in base64 otherwise. The rule was measured on the real engine for
-- every size from 0 to 200 bytes of four contents (DataStoreFormat, docs/values.md).
local DataStoreFormat = require("./DataStoreFormat")
local encodeBase64 = require("./encodeBase64")

local function encodeBufferJson(bytes: buffer, compress: (bytes: buffer) -> buffer): string
    local frame = compress(bytes)
    if buffer.len(frame) + DataStoreFormat.ZSTD_MIN_GAIN <= buffer.len(bytes) then
        return DataStoreFormat.BUFFER_ZJSON_PREFIX .. encodeBase64(frame) .. DataStoreFormat.BUFFER_JSON_SUFFIX
    end
    return DataStoreFormat.BUFFER_JSON_PREFIX .. encodeBase64(bytes) .. DataStoreFormat.BUFFER_JSON_SUFFIX
end

return encodeBufferJson
