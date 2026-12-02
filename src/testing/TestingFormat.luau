-- Constants of the testing helpers.
local DropFormat = require("../modules/drops/DropFormat")
local GamePassFormat = require("../modules/gamePasses/GamePassFormat")
local GiftFormat = require("../modules/gifts/GiftFormat")
local InboxFormat = require("../modules/inbox/InboxFormat")
local OrdersFormat = require("../modules/orders/OrdersFormat")
local ReceiptFormat = require("../modules/receipts/ReceiptFormat")
local RecordsTypes = require("../core/records/RecordsTypes")
local SharedFormat = require("../modules/shared/SharedFormat")
local TestingTypes = require("./TestingTypes")
local TransactionFormat = require("../modules/transactions/TransactionFormat")

-- The zones of the record each official module owns (A15): a slice may not take one of these
-- names, whether the game turns the module on or not. The spec of the record overhead
-- (`bench/overhead/RecordFieldsFormat.spec`) checks the list against the zones the modules register.
local MODULE_ZONES: { { module: TestingTypes.ModuleName, zone: string } } = {
    { module = "receipts", zone = ReceiptFormat.ZONE },
    { module = "inbox", zone = InboxFormat.ZONE_SENT },
    { module = "inbox", zone = InboxFormat.ZONE_APPLIED },
    { module = "inbox", zone = InboxFormat.ZONE_OUTBOX },
    { module = "inbox", zone = InboxFormat.ZONE_PARKED },
    { module = "inbox", zone = InboxFormat.ZONE_INBOX },
    { module = "inbox", zone = InboxFormat.ZONE_SENT_FLOOR },
    { module = "inbox", zone = InboxFormat.ZONE_APPLIED_FLOOR },
    { module = "orders", zone = OrdersFormat.ZONE_ORDERS },
    { module = "orders", zone = OrdersFormat.ZONE_DONE },
    { module = "orders", zone = OrdersFormat.ZONE_REFUSED },
    { module = "orders", zone = OrdersFormat.ZONE_HOLD },
    { module = "transactions", zone = TransactionFormat.ZONE },
    { module = "gifts", zone = GiftFormat.ZONE },
    { module = "drops", zone = DropFormat.ZONE_GROUND },
    { module = "gamePasses", zone = GamePassFormat.ZONE },
}
for _, entry in MODULE_ZONES do
    table.freeze(entry)
end
table.freeze(MODULE_ZONES)

-- The zones a module names per kind the game declares (A15): `shared.<kind>` for the shared mode.
local MODULE_ZONE_PREFIXES: { { module: TestingTypes.ModuleName, prefix: string } } = {
    { module = "shared", prefix = SharedFormat.ZONE_PREFIX },
}
for _, entry in MODULE_ZONE_PREFIXES do
    table.freeze(entry)
end
table.freeze(MODULE_ZONE_PREFIXES)

local SNAPSHOT_KINDS: RecordsTypes.KindsConfig = { slot = {}, member = {} }

return table.freeze({
    MODULE_ZONES = MODULE_ZONES,
    MODULE_ZONE_PREFIXES = MODULE_ZONE_PREFIXES,
    -- The instance the declarations are loaded on.
    CHECK_GAME = "check",
    CHECK_SERVER = "declarations",
    -- The second server of `checkGameCode`, which loads the record again, and its player: a
    -- made-up user id of the right shape.
    CHECK_OTHER_SERVER = "declarations-again",
    CHECK_USER = 1234567890,
    -- How long the visit of `checkGameCode` may take on the clock of the world.
    CHECK_VISIT_SECONDS = 600,
    -- The kinds of records the instance of the snapshot test declares, so a slice of any kind is
    -- accepted (N7): `declare` is the game's own, its configuration is not.
    SNAPSHOT_KINDS = SNAPSHOT_KINDS,
    -- The names of the snapshot files of a slice (design 30.8), and the one key of the JSON form
    -- of a buffer.
    SERIALIZER_FILE = "^serializer(%d+)%.json$",
    VERSION_FILE = "^v(%d+)%.json$",
    BUFFER_KEY = "$buffer",
    -- How long `GetVersionAtTimeAsync` misses a version after the write that made it, in the
    -- memory world and in the bench's fake (requirements section 0): the service answered no
    -- version 0.3 to 0.8 s after a key's writes, and the version before a removal 0.3 s after it.
    -- One second covers every run measured.
    VERSION_AT_LAG_MS = 1000,
})
