-- Constants of the test game.
return table.freeze({
    -- Coins one earn gives, and coins one product gives.
    EARN_COINS = 10,
    PRODUCT_COINS = 100,
    -- The one game pass of the test game (T7): its permanent good is a grant of a product, under
    -- the purchase id `PASS_PURCHASE`, so it is counted, and refused twice, as a receipt is.
    PASS_ID = 7001,
    PASS_PURCHASE = "pass/7001",
    -- The credit an order of the tools gives is kept under `ORDER_PREFIX .. <order id>` among the
    -- coins received (T3, X4): applied twice, it shows as twice the amount.
    ORDER_PREFIX = "order/",
    -- An earn mints a unique item this often.
    MINT_CHANCE = 0.25,
    -- A gift or a coin deposit moves at most this many coins.
    MAX_TRANSFER = 30,
    -- Seconds between two actions of a player.
    TURN_MIN_SECONDS = 1,
    TURN_MAX_SECONDS = 3,
    -- The world chests: a store and keys no player owns.
    WORLD_STORE = "World",
    CHEST_KEY_PREFIX = "chest",
    -- Several chests, so that no single key becomes hot enough to meet its throughput limit.
    CHEST_COUNT = 8,
    -- How many times the game tries a chest write before it leaves the outcome unknown.
    CHEST_ATTEMPTS = 3,
    -- The fields of the data a profile may lack: a list the game reads as empty when absent.
    OPTIONAL_LISTS = table.freeze({ "ground" }),
    -- The other fields a profile may lack: the guild of a library with the capability `shared`.
    OPTIONAL_FIELDS = table.freeze({ "guild" }),
    -- The actions a turn picks from, with their weights. The order is the order of the draw.
    ACTIONS = table.freeze({
        table.freeze({ name = "earn", weight = 50 }),
        table.freeze({ name = "gift", weight = 12 }),
        table.freeze({ name = "trade", weight = 4 }),
        table.freeze({ name = "drop", weight = 8 }),
        table.freeze({ name = "pickUp", weight = 10 }),
        table.freeze({ name = "depositItem", weight = 6 }),
        table.freeze({ name = "depositCoins", weight = 8 }),
        table.freeze({ name = "buy", weight = 1 }),
    }),
})
