-- Constants of the golden records (requirement A35).
return table.freeze({
    -- This version's records, which `lune run golden -- --write` writes and `lune run release`
    -- copies to `bench/golden/v<version>/`.
    RECORDS = "bench/golden/records",
    ROOT = "bench/golden",
    STORE_NAME = "golden",
    PLAYER = 1234567890,
    -- The other side of the trade and of the transfers of the case `modules` (design 38.5).
    FRIEND = 2345678901,
    -- The developer product the golden player bought, its purchase, and the coins it grants. A
    -- later build replays the purchase: these never change.
    PRODUCT = 3000000001,
    PURCHASE_ID = "golden-purchase-1",
    PRODUCT_COINS = 50,
    -- The order support gave the golden player, replayed the same way, and its coins.
    ORDER_ID = "golden-ticket-1",
    ORDER_COINS = 500,
    -- The coins of the trade and of each transfer.
    TRADE_COINS = 10,
    GIFT_COINS = 5,
    -- How long a transfer between two records of one server takes to land, at most.
    GIFT_SECONDS = 30,
    -- How long a load may wait for a record a crashed server left held: past its lease.
    WAIT_SECONDS = 120,
})
