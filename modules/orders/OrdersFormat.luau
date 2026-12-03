-- Constants of the orders module (design 33.1). None is final: the bench fixes them.

-- Reasons an order's operation can be refused for now and accepted later: the lease is not
-- confirmed, a transaction holds the slice, a feature is closed, the server is closing. The order
-- then stays in the key and is tried again after the next save. The same rule as the credits of
-- the inbox (`InboxFormat.TRANSIENT_REASONS`). Typed as a map: it is indexed by any reason.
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

return table.freeze({
    PLUGIN_NAME = "orders",
    -- The zones of `meta` the module owns. `orders` is a third-party zone: any server or tool adds
    -- to it, only the owner removes from it, in the write that carries the order's effect. The
    -- others are owner zones: the ids of the orders done (applied or refused) with their order of
    -- arrival, the refused orders with their reason, and the hold.
    ZONE_ORDERS = "orders",
    ZONE_DONE = "ordersDone",
    ZONE_REFUSED = "ordersRefused",
    ZONE_HOLD = "hold",
    -- The zone the receipts module keeps the granted purchases in, read by a refund order to check
    -- that its purchase was granted (T3). Orders reads it without depending on the receipts package;
    -- `applyOrder.spec` checks it against `ReceiptFormat.ZONE` of the receipts module.
    RECEIPT_GRANTS = "receipts",
    -- The quotas of the inbox (T3): orders waiting in one record, and orders of one sender (`by`)
    -- among them.
    ORDERS_MAX_PENDING = 100,
    ORDERS_MAX_PER_SENDER = 10,
    -- The size of one order as stored (JSON). With the quota, it bounds the zone to 50 KB of the
    -- four megabytes of a key (E7, tunable C1): an order names an operation and small arguments.
    ORDER_MAX_BYTES = 500,
    -- Order ids remembered as done per record, the rule of the receipts: a tool does not send
    -- this many orders to one player in the time it may retry one.
    DONE_KEPT = 500,
    -- Refused orders kept for a tool to read, the most recent.
    REFUSED_KEPT = 50,
    -- How many times a placement that cancelled on a cached value is sent again, after the fresh
    -- read that contradicted the cancel (design 6.5): the rule of the inbox.
    PLACE_CONFIRM_TRIES = 3,
    -- The id of the order a refund ends as: one per purchase, so a refund applies once (T6).
    REFUND_PREFIX = "refund/",
    TRANSIENT_REASONS = TRANSIENT_REASONS,
    -- Counters (X3).
    COUNT_APPLIED = "orders.applied",
    COUNT_REFUSED = "orders.refused",
    COUNT_HELD = "orders.hold",
    COUNT_LIFTED = "orders.lift",
})
