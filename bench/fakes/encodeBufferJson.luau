-- A buffer as HttpService:JSONEncode writes it, given the zstd compressor to use: its bytes in
-- base64, or its zstd frame in base64 under `zbase64` when the frame is shorter than the bytes.
-- That rule is the fakes' reading of the forum samples (short buffers in base64, longer ones
-- compressed); the conformance case `storesBuffers` checks it on the real engine, buffer by buffer.
local DataStoreFormat = require("./DataStoreFormat")
local encodeBase64 = require("./encodeBase64")

local function encodeBufferJson(bytes: buffer, compress: (bytes: buffer) -> buffer): string
    local frame = compress(bytes)
    if buffer.len(frame) < buffer.len(bytes) then
        return DataStoreFormat.BUFFER_ZJSON_PREFIX .. encodeBase64(frame) .. DataStoreFormat.BUFFER_JSON_SUFFIX
    end
    return DataStoreFormat.BUFFER_JSON_PREFIX .. encodeBase64(bytes) .. DataStoreFormat.BUFFER_JSON_SUFFIX
end

return encodeBufferJson
