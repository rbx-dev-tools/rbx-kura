-- Constants of the libraries.

return {
    -- How HttpService:JSONEncode writes a buffer in base64: an object around the bytes. It writes
    -- the bytes compressed by zstd instead (a "zbase64" field) for buffers it can
    -- shrink (docs/values.md). Only the estimate of a size uses this (estimateBytes); measureBytes asks
    -- the encoder.
    BUFFER_JSON_PREFIX = '{"m":null,"t":"buffer","base64":"',
    BUFFER_JSON_SUFFIX = '"}',
}
