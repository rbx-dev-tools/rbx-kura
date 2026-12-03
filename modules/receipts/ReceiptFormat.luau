-- Constants of the receipts module (design 11.2).
return table.freeze({
    PLUGIN_NAME = "receipts",
    -- The field of `meta` the module owns: purchase id -> order of arrival.
    ZONE = "receipts",
    -- Purchase ids remembered per record. The platform replays a receipt for a few days at most,
    -- and a player does not make this many purchases in that time.
    RECEIPTS_KEPT = 500,
    -- Counters (X3).
    COUNT_GRANTED = "receipts.granted",
    COUNT_REPLAYED = "receipts.replayed",
    COUNT_CLOSED = "receipts.refused.closed",
    COUNT_NOT_CONFIRMED = "receipts.refused.notConfirmed",
    COUNT_NO_HANDLER = "receipts.refused.unknownProduct",
    -- A product with no handler here that the receipts of another store of the server handle.
    COUNT_MISROUTED = "receipts.refused.otherStore",
    COUNT_GRANT_REFUSED = "receipts.refused.grant",
    -- A grant that raised, yielded or refused after it changed the data: its receipt is kept.
    COUNT_PARTIAL_GRANT = "receipts.partialGrant",
    COUNT_NOT_SAVED = "receipts.refused.notSaved",
    -- A save of a granted purchase tried again inside the same call (`retrySaves`).
    COUNT_RETRIED = "receipts.retried",
    -- Between two of those tries, in seconds: the pace a game used around ProcessReceipt.
    RETRY_SECONDS = 10,
})
