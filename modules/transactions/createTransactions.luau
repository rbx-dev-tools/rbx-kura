-- The transactions module of an instance (design 11.4): changes to several records this server
-- holds that happen in all of them or in none (T2). Call it before any player is loaded. A game
-- without trades never calls it, and its records carry no zone `tx`.
--
--   local transactions = createTransactions(store)
--   local trade = transactions.transact({
--       transactions.step(sellerId, giveSword, { id = swordId }),
--       transactions.step(buyerId, takeSword, { id = swordId }),
--       transactions.step(buyerId, pay, 50),
--       transactions.step(sellerId, earn, 50),
--   })
--
-- The decisions go to the built-in decision store unless `config.decisions` gives another.
local Kura = require("./roblox_packages/Kura")
local TransactionTypes = require("./TransactionTypes")
local registerTransactions = require("./registerTransactions")

local function createTransactions(store: Kura.Store, config: TransactionTypes.Config?): TransactionTypes.Transactions
    return (registerTransactions(Kura.internal.hostOf(store), config))
end

return createTransactions
