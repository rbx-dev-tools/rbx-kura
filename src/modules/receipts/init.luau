-- The entry of the receipts module (requirement T5): a game requires this folder, never a file
-- inside it, and a game that sells nothing never loads it.
--
--   local Receipts = require(ServerStorage.PlayerData.modules.receipts)
--   local receipts = Receipts.createReceipts(playerData)
local ReceiptTypes = require("@self/ReceiptTypes")
local createReceipts = require("@self/createReceipts")

export type Receipts = ReceiptTypes.Receipts
export type Config = ReceiptTypes.Config
export type ReceiptInfo = ReceiptTypes.ReceiptInfo
export type Answer = ReceiptTypes.Answer
export type Decision = ReceiptTypes.Decision
export type Grant = ReceiptTypes.Grant

return table.freeze({
    createReceipts = createReceipts,
})
