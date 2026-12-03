-- Constants of the tools of a record (X2, X5, design 31.9).

-- The fields a zone of `IN_FLIGHT_ZONES` keeps for good beside the value on its way, by zone: the
-- outcomes the transactions zone resolved (`resolved`, `count`). Any other field of that zone (its
-- `pending` transaction, or one a newer build adds) is on its way.
local KEPT_FIELDS: { [string]: { [string]: boolean } } = { tx = { resolved = true, count = true } }

return table.freeze({
    -- The zones of the modules that hold value on its way (design 11.3, 11.4): the outbox, the
    -- deposits not applied yet, the parked ones, and a transaction. A record with an entry in any
    -- of them refuses its erasure and its restore ("Busy"): removing it would lose that value.
    IN_FLIGHT_ZONES = table.freeze({ "outbox", "inbox", "parked", "tx" }),
    KEPT_FIELDS = table.freeze(KEPT_FIELDS),
})
