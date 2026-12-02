-- Constants of the testing helpers.
local RecordsTypes = require("../core/records/RecordsTypes")
local TestingTypes = require("./TestingTypes")

-- The zones of the record each official module owns (A15): a slice may not take one of these
-- names, whether the game turns the module on or not, installed or not: the names are written here,
-- since the core requires no module (docs/installation.md). The spec of the record overhead
-- (`bench/overhead/RecordFieldsFormat.spec`) checks the list against the zones the modules register.
local MODULE_ZONES: { { module: TestingTypes.ModuleName, zone: string } } = {
    { module = "receipts", zone = "receipts" },
    { module = "inbox", zone = "sent" },
    { module = "inbox", zone = "applied" },
    { module = "inbox", zone = "outbox" },
    { module = "inbox", zone = "parked" },
    { module = "inbox", zone = "inbox" },
    { module = "inbox", zone = "sentFloor" },
    { module = "inbox", zone = "appliedFloor" },
    { module = "orders", zone = "orders" },
    { module = "orders", zone = "ordersDone" },
    { module = "orders", zone = "ordersRefused" },
    { module = "orders", zone = "hold" },
    { module = "transactions", zone = "tx" },
    { module = "gifts", zone = "giftIntents" },
    { module = "drops", zone = "ground" },
    { module = "gamePasses", zone = "passes" },
}
for _, entry in MODULE_ZONES do
    table.freeze(entry)
end
table.freeze(MODULE_ZONES)

-- The zones a module names per kind the game declares (A15): `shared.<kind>` for the shared mode.
local MODULE_ZONE_PREFIXES: { { module: TestingTypes.ModuleName, prefix: string } } = {
    { module = "shared", prefix = "shared." },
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
