-- Constants of the shared mode (design 34). None is final: the bench and the real service fix them.

-- The fields `createShared` takes (C2): any other is refused.
local OPTIONS: { [string]: boolean } = {
    kind = true,
    default = true,
    maxBytes = true,
    maxWriters = true,
    flushSeconds = true,
    readSeconds = true,
    maxPending = true,
    maxIntents = true,
    storeName = true,
}
table.freeze(OPTIONS)

-- Seconds before a failed send is tried again: these, then `RETRY_LAST_SECONDS`, each spread by
-- the jitter. A whole outage costs one attempt a minute per key and server.
local RETRY_SECONDS: { number } = { 6, 12, 30 }
table.freeze(RETRY_SECONDS)

-- The reasons a `give` or a `giveBack` may meet now and not later: the intent waits for another
-- answer. Typed as a map: it is indexed by any reason.
local TRANSIENT: { [string]: boolean } = {
    Busy = true,
    Closing = true,
    Releasing = true,
    NotLoaded = true,
    Limited = true,
    Closed = true,
}
table.freeze(TRANSIENT)

return table.freeze({
    -- The format of a shared key (34.3): neither a session record nor an unlocked one.
    FORMAT = 1,
    -- The store of a kind: `<game>.shared-<kind>.<env>.v<n>`, through `buildName`.
    STORE_PREFIX = "shared-",
    -- The zone of a kind in a player's record.
    ZONE_PREFIX = "shared.",
    KIND_PATTERN = "^[%w_%-]+$",
    OPTIONS = OPTIONS,
    -- The bound of a value, in bytes: a key stays under 200 KB with its log (34.7).
    MAX_BYTES = 100000,
    MAX_WRITERS = 1000,
    FLUSH_SECONDS = 6,
    READ_SECONDS = 30,
    MAX_PENDING = 200,
    MAX_INTENTS = 20,
    RETRY_SECONDS = RETRY_SECONDS,
    RETRY_LAST_SECONDS = 60,
    RETRY_JITTER = 0.2,
    -- What a shutdown gives the sends that wait, within the few seconds of a plug-in's
    -- `beforeClose`.
    CLOSE_SECONDS = 5,
    TRANSIENT = TRANSIENT,
    -- The operation `forgetAsync` sends: the `forget` the kind declared (X5, design 34.8).
    FORGET_OPERATION = "Shared.forget",
})
