-- Constants of the scenario of a purchase that acts on a world (`worldPurchase`).
return table.freeze({
    -- The developer product the servers sell: an effect for a whole world (a made-up id).
    PRODUCT = 1234567890,
    -- How long a story waits for the save of the aimed world before it gives up on a prompt.
    AIM_SECONDS = 20,
    -- Rounds of "present every receipt not granted, then spend every voucher" at the end of a story.
    SETTLE_ROUNDS = 6,
})
