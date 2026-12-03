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
-- With `instances`, one module over several instances of this server (design 36): a store of
-- players, of worlds, of chests, any number, and one call takes participants from all of them.
--
--   local transactions = createTransactions(players, { instances = { worlds, chests } })
--
-- The decisions go to the built-in decision store unless `config.decisions` gives another.
local Kura = require("./roblox_packages/Kura")
local TransactionTypes = require("./TransactionTypes")
local registerTransactions = require("./registerTransactions")

local function createTransactions(store: Kura.Store, config: TransactionTypes.Config?): TransactionTypes.Transactions
    local others: { Kura.Host } = {}
    local instances: { Kura.Store } = (config and config.instances) or {}
    for _, instance in instances do
        table.insert(others, Kura.internal.hostOf(instance))
    end
    return (registerTransactions(Kura.internal.hostOf(store), config, others))
end

return createTransactions
