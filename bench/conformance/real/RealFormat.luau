-- Constants of the conformance suite's run on a real Roblox server, shared by the task and by the
-- runner that reads its output.
return table.freeze({
    -- Every store of a run starts with this, so a listing by prefix finds what a run left behind.
    STORE_PREFIX = "rbxpd-ci",
    -- The store of the cases and the one of the measurements.
    PURPOSE_CASES = "cases",
    PURPOSE_PROBES = "probes",
    PURPOSES = table.freeze({ "cases", "probes" }),
    -- The stores a case uses as a game uses a store per player (requirement N7): this purpose
    -- followed by an index, at most `MAX_OWN_STORES` of them, so the cleanup finds them all in one
    -- page of the listing of the run's stores.
    PURPOSE_OWN = "own",
    MAX_OWN_STORES = 20,
    -- Roblox refuses a longer data store name.
    STORE_NAME_LENGTH = 50,
    -- What a printed line starts with when it is a record. The rest of the line is its JSON.
    RECORD_PREFIX = "CONFORMANCE-RECORD ",
    -- An error text longer than this is cut in a record: a log line has a size limit.
    MESSAGE_LENGTH = 400,
    -- A note of a case longer than this is cut: it is one log line too.
    NOTE_LENGTH = 2000,
    -- A case that has not returned by then is reported failed and left behind.
    CASE_TIMEOUT_SECONDS = 120,
    -- No measurement starts later than this into the task, which Open Cloud stops at 300 seconds.
    MEASURE_DEADLINE_SECONDS = 200,
    -- The request types whose budget is read around a call.
    BUDGET_TYPES = table.freeze({ "GetAsync", "SetIncrementAsync", "UpdateAsync" }),
    -- The request types `budgetFamilies` reads around each call: the legacy family the library's
    -- port reads, then the standard one the throttle codes name.
    FAMILY_TYPES = table.freeze({ "GetAsync", "SetIncrementAsync", "UpdateAsync", "StandardRead", "StandardWrite" }),
    -- How many calls of each kind `budgetFamilies` makes, each on its own key so no read is cached.
    FAMILY_CALLS = 3,
    -- The keys the runner writes from outside the server, a little more than once a second, as
    -- `{ n = count }`.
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
})
