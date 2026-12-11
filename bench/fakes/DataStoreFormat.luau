-- Limits and error texts of the fake data store.
--
-- Experience limits, per-key throughput and value size are those of Roblox's "Error codes and
-- limits" page as read on 2026-11-30. The per-server figures and the cache come from the first run
-- of the conformance suite on the real service (docs/bench.md), where they were measured, and from
-- the same page where they were not. The texts of the throttle codes are the ones that page gives
-- (301 to 306, and the codes of the experience limits, which have no number): the library tells
-- them apart by these texts, so the fake raises the real ones (`classifyThrottle`).
local DataStoreTypes = require("./DataStoreTypes")

-- `table.freeze` behind a plain type. The new type solver gives what `table.freeze` returns, and
-- the variable it was called on, read-only properties, which a parameter of type `Limits` does
-- not accept; frozen through this, the tables keep the types they are declared with.
local function freeze<T>(value: T): T
    -- `table.freeze` wants a table, and `T` is whatever table type the caller declared: Luau cannot
    -- bound a generic to tables, so the value goes through `unknown` to the table it is.
    table.freeze((value :: unknown) :: { [unknown]: unknown })
    return value
end

local LIMITS: DataStoreTypes.Limits = {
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
    -- Size of one value: a value whose HttpService:JSONEncode length reaches this is refused.
    -- Measured by run gh-46513061746-1: a JSON of 4,194,303 bytes accepted, 4,194,304 refused,
    -- and 6 MiB of zeros (a JSON of 320 bytes) accepted.
    valueBytes = 4 * 1024 * 1024,
}
local QUEUE_FULL_CODE: { [string]: number } = {
    GetAsync = 301,
    SetAsync = 302,
    UpdateAsync = 304,
    RemoveAsync = 306,
}

return table.freeze({
    LIMITS = freeze(LIMITS),
    -- How long a server may serve a value from its cache instead of asking the service: up to the
    -- 4 seconds Roblox documents. Each cached value draws its own lifetime from the seed in this
    -- range, so a run meets both the stale read and the fresh one.
    CACHE_SECONDS = table.freeze({ min = 0, max = 4 }),
    -- The request types a server has a budget for.
    REQUEST_TYPES = table.freeze({ "GetAsync", "SetIncrementAsync", "UpdateAsync" }),
    -- Round trip of one request, in seconds.
    LATENCY = table.freeze({ min = 0.05, max = 0.3 }),
    -- How long after it reached the service a write hit by `lateCommit` lands, in seconds: past a
    -- retry a second later and past the next renewal of a session (10 s), so a late copy can land
    -- after a later write of the same server. Not measured: sert's `late` fault (credited in
    -- docs/bench.md) lands at least 0.25 s and twice the latency later; ours reaches further.
    LATENESS = table.freeze({ min = 0.25, max = 20 }),
    QUEUE_FULL_CODE = freeze(QUEUE_FULL_CODE),
    ERROR_SERVICE = "502: API Services rejected request with error. HTTP 500 (Internal Server Error)",
    ERROR_VALUE_TOO_LARGE = "105: Serialized value exceeds 4MB limit.",
    ERROR_KEY_NAME = "102: Key name is empty or exceeds the 50 character limit",
    ERROR_CANNOT_STORE = "104: Cannot store this value in a data store",
    -- The user ids and the metadata of a key, as run gh-48784768877 measured them (requirements,
    -- section 0): 4 user ids are accepted and 5 refused, by SetAsync and by the ids a transform of
    -- UpdateAsync returns alike, and nothing is stored. Metadata of 3 pairs totalling 250
    -- characters (keys and values, one byte each) is accepted, 290 refused, and 150 characters of
    -- a two byte character (297 bytes) refused, so the 300 counts bytes of more than the keys and
    -- values. The fake counts the JSON of the metadata, `{"a":"...","b":"...","c":"..."}`, 19 bytes
    -- more than keys and values for 3 pairs. Run gh-48810381598 placed the limit: 280 characters
    -- in 3 pairs accepted, 281 refused, so a JSON of 299 bytes passes and one of exactly 300 is
    -- refused, whatever "exceeds" says; every other probe of both runs agrees (258, 259 and 269
    -- accepted, 309 and 316 refused). `METADATA_BYTES` is the first size refused. Error texts as the
    -- service raised them.
    USER_IDS_PER_KEY = 4,
    METADATA_BYTES = 300,
    ERROR_USER_IDS = "512: UserID size exceeds limit of 4",
    ERROR_METADATA_SIZE = "511: Metadata attribute size exceeds 300 bytes limit.",
    -- What `stableEncode` remembers of the texts it wrote, strings and numbers: at most this many,
    -- and this many bytes of text; past either, it forgets them all and starts again.
    ENCODE_MEMORY_ENTRIES = 50000,
    ENCODE_MEMORY_BYTES = 32 * 1024 * 1024,
    -- How HttpService:JSONEncode writes a buffer, and so how a data store keeps it (docs/values.md):
    -- an object around its bytes, in base64, or compressed by zstd and then in base64 under the key
    -- `zbase64`. Both forms come from Roblox's own output (forum samples, then the conformance case
    -- `storesBuffers`).
    BUFFER_JSON_PREFIX = '{"m":null,"t":"buffer","base64":"',
    BUFFER_ZJSON_PREFIX = '{"m":null,"t":"buffer","zbase64":"',
    BUFFER_JSON_SUFFIX = '"}',
    -- The zstd level HttpService:JSONEncode compresses a buffer with: every compressed buffer of
    -- run gh-46513061746-1 (4 contents, 1 KB to 3 MB) was exactly the frame of
    -- EncodingService:CompressBuffer at level 1.
    ZSTD_LEVEL = 1,
    -- JSONEncode writes a buffer compressed when its zstd frame is at least this many bytes shorter
    -- than its bytes, and in base64 otherwise. Measured by the same run for every size from 0 to
    -- 200 bytes of 4 contents: zeros switch at 19 bytes, a repeated text at 37, packed records go
    -- back and forth between 121 and 150 as their frame does, random bytes never compress. Among
    -- the rules tried (frame shorter by 1 to 17 bytes, base64 lengths of the frame and the bytes
    -- compared with 0 to 16 bytes of margin, JSON lengths compared), this one alone gives every
    -- form measured.
    ZSTD_MIN_GAIN = 2,
    -- The first four bytes of a zstd frame.
    ZSTD_MAGIC = "\x28\xB5\x2F\xFD",
})
