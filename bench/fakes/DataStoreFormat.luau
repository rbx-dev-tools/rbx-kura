-- Limits and error texts of the fake data store.
--
-- Experience limits, per-key throughput and value size are those of Roblox's "Error codes and
-- limits" page as read on 2026-11-30. The per-server figures and the cache come from the first run
-- of the conformance suite on the real service (docs/bench.md), where they were measured, and from
-- the same page where they were not. The error texts are approximations: no code of the bench or of
-- the conformance suite depends on their wording.
return table.freeze({
    LIMITS = table.freeze({
        -- Per experience and per minute: 300 + 40 x players for reads, 300 + 20 x players for writes.
        experienceBase = 300,
        experienceReadPerPlayer = 40,
        experienceWritePerPlayer = 20,
        -- Per server and per minute, for each request type: 60 + 40 x players of that server.
        -- Measured for a server with no player: 6 requests came back in 6 idle seconds.
        serverBase = 60,
        serverPerPlayer = 40,
        -- A new server with no player reports 120 of each type: two minutes' worth. Measured.
        serverStartMinutes = 2,
        -- Not measured: a budget was seen at 146, so it holds more than its start. Three minutes'
        -- worth is a guess.
        serverCapMinutes = 3,
        -- Requests over the server rate wait in a queue of this length; the next one fails.
        queueLength = 30,
        -- Write throughput of one key, as documented. UNCONFIRMED and not enforced by the fake: on
        -- the real service three writes of 1.6 MB to one key in a few seconds were all accepted,
        -- so what happens past the limit (and when) is not known yet.
        keyBytesPerMinute = 4 * 1024 * 1024,
        -- Size of one value.
        valueBytes = 4 * 1024 * 1024,
    }),
    -- How long a server may serve a value from its cache instead of asking the service: up to the
    -- 4 seconds Roblox documents. Each cached value draws its own lifetime from the seed in this
    -- range, so a run meets both the stale read and the fresh one.
    CACHE_SECONDS = table.freeze({ min = 0, max = 4 }),
    -- The request types a server has a budget for.
    REQUEST_TYPES = table.freeze({ "GetAsync", "SetIncrementAsync", "UpdateAsync" }),
    -- Round trip of one request, in seconds.
    LATENCY = table.freeze({ min = 0.05, max = 0.3 }),
    QUEUE_FULL_CODE = table.freeze({
        GetAsync = 301,
        SetAsync = 302,
        UpdateAsync = 304,
        RemoveAsync = 306,
    }),
    ERROR_SERVICE = "502: API Services rejected request with error. HTTP 500 (Internal Server Error)",
    ERROR_VALUE_TOO_LARGE = "105: Serialized value exceeds the size limit of a key",
    ERROR_KEY_NAME = "102: Key name is empty or exceeds the 50 character limit",
    ERROR_CANNOT_STORE = "104: Cannot store this value in a data store",
    -- How HttpService:JSONEncode writes a buffer, and so how a data store keeps it (docs/values.md):
    -- an object around its bytes, in base64, or compressed by zstd and then in base64 under the key
    -- `zbase64`. Both forms come from Roblox's own output (forum samples, then the conformance case
    -- `storesBuffers`).
    BUFFER_JSON_PREFIX = '{"m":null,"t":"buffer","base64":"',
    BUFFER_ZJSON_PREFIX = '{"m":null,"t":"buffer","zbase64":"',
    BUFFER_JSON_SUFFIX = '"}',
    -- The zstd level the fakes compress a buffer with. NOT MEASURED YET: blocks of small inputs are
    -- the same at every level from 1 to 9, which is all the forum samples show. The case
    -- `storesBuffers` compares Roblox's frames with every level of EncodingService and reports the
    -- one that matches; put it here.
    ZSTD_LEVEL = 3,
    -- The first four bytes of a zstd frame.
    ZSTD_MAGIC = "\x28\xB5\x2F\xFD",
})
