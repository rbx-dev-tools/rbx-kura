-- The named operations of the test game (requirement A4), by the name a session applies them
-- with. A migration `<name>` is the operation `migration.<name>`, and its way back, when it has one,
-- `migrationDown.<name>`.
local GameTypes = require("./GameTypes")
local addItem = require("./operations/addItem")
local chestCoins = require("./operations/chestCoins")
local chestItem = require("./operations/chestItem")
local depositDebit = require("./operations/depositDebit")
local dropMark = require("./operations/dropMark")
local dropRestore = require("./operations/dropRestore")
local earn = require("./operations/earn")
local giftCredit = require("./operations/giftCredit")
local giftDebit = require("./operations/giftDebit")
local grantPurchase = require("./operations/grantPurchase")
local guildMark = require("./operations/guildMark")
local guildUnmark = require("./operations/guildUnmark")
local leak = require("./operations/leak")
local migrateFailing = require("./operations/migrateFailing")
local migrateMisshape = require("./operations/migrateMisshape")
local migrateRenameGame = require("./operations/migrateRenameGame")
local migrateSeason = require("./operations/migrateSeason")
local migrateStamp = require("./operations/migrateStamp")
local mint = require("./operations/mint")
local refundPurchase = require("./operations/refundPurchase")
local takeDropped = require("./operations/takeDropped")
local takeItem = require("./operations/takeItem")
local unmigrateSeason = require("./operations/unmigrateSeason")
local writeNote = require("./operations/writeNote")

local gameOperations: { [string]: GameTypes.Operation } = {
    earn = earn,
    leak = leak,
    mint = mint,
    giftDebit = giftDebit,
    giftCredit = giftCredit,
    takeItem = takeItem,
    addItem = addItem,
    dropMark = dropMark,
    dropRestore = dropRestore,
    takeDropped = takeDropped,
    depositDebit = depositDebit,
    chestCoins = chestCoins,
    chestItem = chestItem,
    grantPurchase = grantPurchase,
    refundPurchase = refundPurchase,
    writeNote = writeNote,
    guildMark = guildMark,
    guildUnmark = guildUnmark,
    ["migration.stamp"] = migrateStamp,
    ["migration.failing"] = migrateFailing,
    ["migration.misshape"] = migrateMisshape,
    ["migration.renameGame"] = migrateRenameGame,
    ["migration.season"] = migrateSeason,
    -- The way back of a migration (S3): `migrationDown.<name>`.
    ["migrationDown.season"] = unmigrateSeason,
}

return gameOperations
