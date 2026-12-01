-- Constants of the testing helpers.
local DropFormat = require("../modules/drops/DropFormat")
local GamePassFormat = require("../modules/gamePasses/GamePassFormat")
local InboxFormat = require("../modules/inbox/InboxFormat")
local ReceiptFormat = require("../modules/receipts/ReceiptFormat")
local TestingTypes = require("./TestingTypes")

-- The zones of the record each official module owns (A15): a slice may not take one of these
-- names, whether the game turns the module on or not. The transactions module adds its own when it
-- lands.
local MODULE_ZONES: { { module: TestingTypes.ModuleName, zone: string } } = {
    { module = "receipts", zone = ReceiptFormat.ZONE },
    { module = "inbox", zone = InboxFormat.ZONE_SENT },
    { module = "inbox", zone = InboxFormat.ZONE_APPLIED },
    { module = "inbox", zone = InboxFormat.ZONE_OUTBOX },
    { module = "inbox", zone = InboxFormat.ZONE_PARKED },
    { module = "inbox", zone = InboxFormat.ZONE_INBOX },
    { module = "drops", zone = DropFormat.ZONE_GROUND },
    { module = "gamePasses", zone = GamePassFormat.ZONE },
}
for _, entry in MODULE_ZONES do
    table.freeze(entry)
end
table.freeze(MODULE_ZONES)

return table.freeze({
    MODULE_ZONES = MODULE_ZONES,
    -- The instance the declarations are loaded on.
    CHECK_GAME = "check",
    CHECK_SERVER = "declarations",
})
