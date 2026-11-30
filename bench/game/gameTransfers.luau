-- The transfers of the test game (requirement T1), by the name a game sends them with: the
-- operation that debits the source and the one that credits the target.
local GameTypes = require("./GameTypes")

local gameTransfers: { [string]: GameTypes.Transfer } = {
    gift = { debit = "giftDebit", credit = "giftCredit" },
    depositCoins = { debit = "depositDebit", credit = "chestCoins" },
    depositItem = { debit = "takeItem", credit = "chestItem" },
}

return gameTransfers
