-- The capability `transactions` of the core's adapter: `Library.transact` through the transactions
-- module (`src/modules/transactions`, design 11.4), the way a game is meant to use it. Each step of
-- the game is a step of the module on the record of its session, under the operation of the core
-- of the same name; the call waits for the `Pending` to settle and says what it settled as.
local AdapterTypes = require("./AdapterTypes")
local CoreAdapterTypes = require("./CoreAdapterTypes")
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local TransactionTypes = require("../../src/modules/transactions/TransactionTypes")
local createTransactions = require("../../src/modules/transactions/createTransactions")
local exhaustiveMatch = require("../../src/libraries/exhaustiveMatch")

type CoreOperations = CoreAdapterTypes.CoreOperations

local function createCoreTransact(
    playerData: PlayerDataTypes.PlayerData,
    operations: CoreOperations,
    userOf: (session: AdapterTypes.Session) -> number?,
    decisions: TransactionTypes.DecisionStore
): (steps: { AdapterTypes.Step }) -> AdapterTypes.TransactOutcome
    local transactions = createTransactions(playerData.host, { decisions = decisions })

    return function(steps: { AdapterTypes.Step }): AdapterTypes.TransactOutcome
        local list: { PlayerDataTypes.OperationStep } = {}
        for _, step in steps do
            local userId, operation = userOf(step.session), operations[step.operation]
            if userId == nil or operation == nil then
                -- A session that ended, or an operation the game does not have: nothing started.
                return "abandoned"
            end
            table.insert(list, transactions.step(userId, operation, step.args))
        end
        local pending = transactions.transact(list)
        pending.await()
        local status: PlayerDataTypes.PendingStatus = pending.status()
        if status == "done" then
            return "done"
        elseif status == "unresolved" then
            return "unresolved"
        elseif status == "failed" then
            -- Refused before any write, or aborted: no record holds it, and none ever will.
            return "abandoned"
        elseif status == "pending" then
            error("transactions: a Pending still pending after its await", 0)
        end
        return exhaustiveMatch(status)
    end
end

return createCoreTransact
