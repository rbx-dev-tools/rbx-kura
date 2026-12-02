-- Constants of the libraries.

return table.freeze({
    -- The metatable of a cache whose keys are tables: a table nothing else holds is forgotten.
    WEAK_KEYS = table.freeze({ __mode = "k" }),
    -- How HttpService:JSONEncode writes a buffer in base64: an object around the bytes. It writes
    -- the bytes compressed by zstd instead, under a "zbase64" key one byte longer, when the frame
    -- is at least 2 bytes shorter than the bytes (docs/values.md). Only the estimate of a size uses
    -- this (estimateBytes); measureBytes asks the encoder.
    BUFFER_JSON_PREFIX = '{"m":null,"t":"buffer","base64":"',
    BUFFER_JSON_SUFFIX = '"}',
    -- The 64 letters of standard base64 (RFC 4648), in the order of their values
    -- (`encodeBase64`, `decodeBase64`).
    BASE64_ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/",
    -- The shortest buffer JSONEncode can compress: a zstd frame of content takes 10 bytes at least
    -- (header 6, block header 3, one byte of block), and it must be 2 bytes shorter than the bytes.
    BUFFER_SHORTEST_COMPRESSED = 12,
    -- How the bench's JSON encoder writes the numbers that %.17g writes shorter (estimateBytes, which
    -- must never count less): -0 as "-0.0"; an integer below 1e21 may be written with all its
    -- digits (1e17 as 100000000000000000); a number from 1e-5 up to 1e-4 in fixed notation
    -- (0.0000152587890625), one byte longer than %g's exponent form.
    NEGATIVE_ZERO_JSON = "-0.0",
    INTEGER_DIGITS_BELOW = 1e21,
    FIXED_SMALL_FROM = 1e-5,
    FIXED_SMALL_BELOW = 1e-4,
    -- Between two tries of one page of a listing (`readPagesAsync`), in seconds, then the last delay
    -- for each try after those; the jitter spreads servers that list at the same time.
    PAGE_RETRY_SECONDS = table.freeze({ 1, 2, 4, 8 }),
    PAGE_RETRY_LAST_SECONDS = 8,
    PAGE_RETRY_JITTER = 0.25,
})
