-- The receipts module of Kura, a package of its own (docs/installation.md).
-- Developer products: the purchase id and the grant in one write (T5).
-- A game installs it only if it wants it, and turns it on with `create`, given the instance of
-- the core, before any player is loaded:
--
--   local Receipts = require(ServerStorage.Packages.Receipts)
--   local receipts = Receipts.create(store)
--
-- Every type of `ReceiptTypes.luau` is named through this entry. The module reaches the core only
-- through the entry of Kura, as a third-party plug-in would (design 11.1).
local ReceiptTypes = require("@self/ReceiptTypes")
local createReceipts = require("@self/createReceipts")

export type Id = ReceiptTypes.Id
export type ReceiptInfo = ReceiptTypes.ReceiptInfo
export type Answer = ReceiptTypes.Answer
export type Decision = ReceiptTypes.Decision
export type Grant = ReceiptTypes.Grant
export type Config = ReceiptTypes.Config
export type SessionState = ReceiptTypes.SessionState
export type Context = ReceiptTypes.Context
export type Receipts = ReceiptTypes.Receipts

return table.freeze({
    -- Developer products: the purchase id and the grant in one write (T5).
    create = createReceipts,
})
