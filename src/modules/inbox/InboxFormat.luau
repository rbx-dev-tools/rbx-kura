-- Constants of the transfers module (design 5.2 and 11.3). None is final: the bench fixes them.

-- Reasons an operation can be refused for now and accepted later: value cannot move, a
-- transaction holds the slice, the server is closing. A credit refused for one of them waits; a
-- credit refused for anything else is parked. Typed as a map: it is indexed by any reason.
local TRANSIENT_REASONS: { [string]: boolean } = {
    NotConfirmed = true,
    Busy = true,
    Closing = true,
    Closed = true,
    Limited = true,
    NotLoaded = true,
    Releasing = true,
}
table.freeze(TRANSIENT_REASONS)

-- Seconds before a deposit that failed or met a full inbox is tried again: these, then
-- `DELIVERY_RETRY_LAST_SECONDS` for ever, each spread by the jitter.
local DELIVERY_RETRY_SECONDS: { number } = { 2, 4, 8, 16, 32 }
table.freeze(DELIVERY_RETRY_SECONDS)

return table.freeze({
    -- The zones of `meta` the module owns. The first four are written by the owner only; the
    -- inbox is a third-party zone: any server adds to it, only the owner removes from it.
    ZONE_SENT = "sent",
    ZONE_APPLIED = "applied",
    ZONE_OUTBOX = "outbox",
    ZONE_PARKED = "parked",
    ZONE_INBOX = "inbox",
    -- Between a record name and a sequence number in the key of an entry: "player/u1234567890#3".
    KEY_SEPARATOR = "#",

    -- T3 quotas: entries waiting in one inbox, and entries of one sender among them.
    INBOX_MAX_ENTRIES = 100,
    INBOX_MAX_PER_SENDER = 10,
    -- A sender with this many transfers not yet acknowledged is refused at once.
    OUTBOX_MAX_ENTRIES = 20,
    DELIVERY_RETRY_SECONDS = DELIVERY_RETRY_SECONDS,
    DELIVERY_RETRY_LAST_SECONDS = 60,
    DELIVERY_RETRY_JITTER = 0.25,
    -- How long a delivery loop with nothing due sleeps before it looks again by itself. A save
    -- of this server wakes it earlier.
    DELIVERY_IDLE_SECONDS = 60,
    -- How many times a deposit that cancelled on a cached value is sent again at once, after the
    -- fresh read that contradicted the cancel (design 6.5).
    DEPOSIT_CONFIRM_TRIES = 3,
    -- The switch a transfer belongs to when its declaration names none (design 11.6).
    DEFAULT_CHANNEL = "gifts",
    TRANSIENT_REASONS = TRANSIENT_REASONS,
})
