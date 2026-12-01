-- Constants of the receipts module (design 11.2).
return table.freeze({
    PLUGIN_NAME = "receipts",
    -- The field of `meta` the module owns: purchase id -> order of arrival.
    ZONE = "receipts",
    -- The channel of the core the shop goes through (`allow`): the switch `shop` closes it (X1).
    CHANNEL = "shop",
    -- Purchase ids remembered per record. The platform replays a receipt for a few days at most,
    -- and a player does not make this many purchases in that time.
    RECEIPTS_KEPT = 500,
    -- Counters (X3).
    COUNT_GRANTED = "receipts.granted",
    COUNT_REPLAYED = "receipts.replayed",
    COUNT_CLOSED = "receipts.refused.closed",
    COUNT_NOT_CONFIRMED = "receipts.refused.notConfirmed",
    COUNT_NO_HANDLER = "receipts.refused.unknownProduct",
    COUNT_GRANT_REFUSED = "receipts.refused.grant",
    -- A grant that raised, and one that yielded and was stopped (A12): bugs of the game.
    COUNT_GRANT_RAISED = "receipts.grant.raised",
    COUNT_GRANT_YIELDED = "receipts.grant.yielded",
    COUNT_NOT_SAVED = "receipts.refused.notSaved",
})
