-- Constants of the gifts module (design 32.6, requirement A33).
return table.freeze({
    PLUGIN_NAME = "gifts",
    -- The zone of the giver's record the module owns: product id, as text -> the receiver the
    -- giver chose before the purchase prompt.
    ZONE = "giftIntents",
    -- Counters (X3).
    COUNT_PREPARED = "gifts.prepared",
    COUNT_SENT = "gifts.sent",
    -- A receipt of a gift product with no receiver chosen: not granted, the platform asks again.
    COUNT_NO_INTENT = "gifts.refused.noIntent",
    -- A receipt whose send the inbox refused (a closed feature, a full outbox...).
    COUNT_SEND_REFUSED = "gifts.refused.send",
})
