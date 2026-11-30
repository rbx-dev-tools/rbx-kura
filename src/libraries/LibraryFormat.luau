-- Constants of the libraries.

return table.freeze({
    -- How HttpService:JSONEncode writes a buffer in base64: an object around the bytes. It writes
    -- the bytes compressed by zstd instead, under a "zbase64" key one byte longer, when the frame
    -- is at least 2 bytes shorter than the bytes (docs/values.md). Only the estimate of a size uses
    -- this (estimateBytes); measureBytes asks the encoder.
    BUFFER_JSON_PREFIX = '{"m":null,"t":"buffer","base64":"',
    BUFFER_JSON_SUFFIX = '"}',
    -- The shortest buffer JSONEncode can compress: a zstd frame of content takes 10 bytes at least
    -- (header 6, block header 3, one byte of block), and it must be 2 bytes shorter than the bytes.
    BUFFER_SHORTEST_COMPRESSED = 12,
})
