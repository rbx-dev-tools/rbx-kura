-- The trade of the run (`trade`): the transactions module on the core of one role, with its
-- built-in decision store (a data store of the instance, named by the naming function), and the
-- two operations of the trade on the slice of the run. Only the role that plays the trade gets
-- it, so the other scenarios run on a core with no module, as they were first measured.
--
-- `decision` reads the decision key of a transaction past the wire, without the cache: whether
-- the built-in store still holds it.
local CoreRunTypes = require("./CoreRunTypes")
local KuraTypes = require("../../src/KuraTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local TransactionFormat = require("../../modules/transactions/TransactionFormat")
local createTransactions = require("../../modules/transactions/createTransactions")
local hostOf = require("../../src/core/store/hostOf")

type Id = KuraTypes.Id
type Progress = CoreRunTypes.Progress

local function createStageTrade(
    store: KuraTypes.Store,
    progress: KuraTypes.Slice<Progress>,
    services: ServiceTypes.Services
): CoreRunTypes.StageTrade
    local transactions = createTransactions(store)
    local decisionStore = hostOf(store).storeName(TransactionFormat.DECISION_KIND)
    local pay = progress.operation({
        name = "Progress.pay",
        run = function(data, coins: number): (Progress?, string?)
            if data.coins < coins then
                return nil, "NotEnough"
            end
            return { coins = data.coins - coins, visits = data.visits }, nil
        end,
    })
    local earn = progress.operation({
        name = "Progress.earn",
        run = function(data, coins: number)
            return { coins = data.coins + coins, visits = data.visits }, nil
        end,
    })
    return {
        trade = function(from: Id, to: Id, coins: number): KuraTypes.Pending<nil>
            return transactions.transact({
                transactions.step(from, pay, coins),
                transactions.step(to, earn, coins),
            })
        end,
        decision = function(transaction: string): boolean?
            local held: boolean? = nil
            pcall(function()
                held = (services.dataStores.getFresh(decisionStore, transaction)) ~= nil
            end)
            return held
        end,
    }
end

return createStageTrade
