-- Constants of the conformance suite's run on a real Roblox server, shared by the task and by the
-- runner that reads its output.
return table.freeze({
    -- Every store of a run starts with this, so a listing by prefix finds what a run left behind.
    STORE_PREFIX = "rbxpd-ci",
    -- The store of the cases and the one of the measurements.
    PURPOSE_CASES = "cases",
    PURPOSE_PROBES = "probes",
    PURPOSES = table.freeze({ "cases", "probes" }),
    -- Roblox refuses a longer data store name.
    STORE_NAME_LENGTH = 50,
    -- What a printed line starts with when it is a record. The rest of the line is its JSON.
    RECORD_PREFIX = "CONFORMANCE-RECORD ",
    -- An error text longer than this is cut in a record: a log line has a size limit.
    MESSAGE_LENGTH = 400,
    -- A case that has not returned by then is reported failed and left behind.
    CASE_TIMEOUT_SECONDS = 120,
    -- No measurement starts later than this into the task, which Open Cloud stops at 300 seconds.
    MEASURE_DEADLINE_SECONDS = 200,
    -- The request types whose budget is read around a call.
    BUDGET_TYPES = table.freeze({ "GetAsync", "SetIncrementAsync", "UpdateAsync" }),
    -- The keys the runner writes from outside the server, about once a second, as `{ n = count }`.
    OUTSIDE_CACHE_KEY = "outsideCache",
    OUTSIDE_CONTENDED_KEY = "outsideContended",
    -- Written by the task first, so the store exists before the runner writes to it.
    OUTSIDE_MARKER_KEY = "outsideMarker",
    -- How long a measurement waits for the first outside write, and how often it looks. The pause
    -- is longer than the 4 seconds a server may serve a read from its cache.
    OUTSIDE_WAIT_SECONDS = 30,
    OUTSIDE_POLL_SECONDS = 5,
    -- How long a transform holds its call open so that an outside write lands in between.
    SPIN_SECONDS = 1.5,
    -- Three writes of this size pass the 4 MB a key accepts in a minute.
    THROUGHPUT_CHUNK_BYTES = 1_600_000,
    THROUGHPUT_WRITES = 3,
    -- A write that has not returned by then is reported as waiting.
    THROUGHPUT_WAIT_SECONDS = 25,
    REFILL_SECONDS = 6,
    -- A made-up user id of the right shape, attached to one key of the metadata measurement.
    PLACEHOLDER_USER_ID = 1234567890,
})
