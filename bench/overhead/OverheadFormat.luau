-- Constants of the record overhead measure (docs/bench.md). The ids are made up, of the shape and
-- length of real ones: a job id is a GUID, a user id has ten digits.
local SliceFormat = require("../../src/core/slices/SliceFormat")

return table.freeze({
    -- The limit of a value, as the library checks it (requirements, section 0, E7).
    LIMIT_BYTES = SliceFormat.VALUE_LIMIT_BYTES,
    -- The server that plays the hour, and the server that loads the record before it.
    JOB = "8f14e45f-ceea-467f-a2b1-6c3d1a9e7b20",
    OTHER_JOB = "c9f0f895-fb98-4b91-8f2a-6d3e5a7b1c04",
    PLAYER = 1234567890,
    FRIEND = 2345678901,
    PRODUCT = 1234567890,
    -- A purchase id as `ProcessReceipt` hands it: taken as 32 hexadecimal characters for both
    -- libraries, so the comparison does not depend on it.
    PURCHASE_ID_LENGTH = 32,
    -- The typical hour: purchases, gifts sent and received, one support order.
    PURCHASES = 3,
    GIFTS_SENT = 2,
    GIFTS_RECEIVED = 2,
    GIFT_AMOUNT = 50,
    ORDER_ID = "ticket-20261202-0042",
    -- An hour of play, in steps of the memory world's clock.
    HOUR_SECONDS = 3600,
    STEP_SECONDS = 10,
    -- The worst case of the zones the game's catalogue bounds (gift products, passes), and the
    -- prefix of the marker names: assumptions, said with the figures.
    MARKER_NAME = "event-2026-winter-login-reward-",
    GIFT_PRODUCTS = 10,
    PASSES = 20,
    -- The order id of the worst case: a GUID, as a tool would mint it.
    WORST_ORDER_ID = "6f1d2c3b-4a59-4e87-9c6b-%012d",
    -- The ProfileStore guide's cache of purchase ids (https://madstudioroblox.github.io/ProfileStore/devproducts/).
    PROFILESTORE_PURCHASE_CACHE = 100,
})
