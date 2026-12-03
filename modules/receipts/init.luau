-- The receipts module of Kura, a package of its own (docs/installation.md).
-- Developer products: the purchase id and the grant in one write (T5).
-- A game installs it only if it wants it, and turns it on with `create`, given the instance of
-- the core, before any player is loaded:
--
--   local Receipts = require(ServerStorage.Packages.Receipts)
--   local receipts = Receipts.create(store)
--
-- The types a game names are exported here; the module's other types are its own, outside
-- the 1.0 promise. The module reaches the core only through the entry of Kura, as a
-- third-party plug-in would (design 11.1).
local ReceiptTypes = require("@self/ReceiptTypes")
local createReceipts = require("@self/createReceipts")

export type ReceiptInfo = ReceiptTypes.ReceiptInfo
export type Answer = ReceiptTypes.Answer
export type Decision = ReceiptTypes.Decision
export type Grant = ReceiptTypes.Grant
export type Config = ReceiptTypes.Config
export type Receipts = ReceiptTypes.Receipts

return table.freeze({
    -- Developer products: the purchase id and the grant in one write (T5).
    create = createReceipts,
})
