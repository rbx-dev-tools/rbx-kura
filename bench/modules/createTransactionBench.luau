-- The transactions module on the real core, for the specs that call one of its functions with a
-- state they made: one server of a simulated experience (`testing/createMemoryWorld`) with the
-- coins game, the module on its host, and a decision store in memory. Everything answers inside
-- the call, so a transaction runs from its prepares to its report before `transact` returns.
--
-- `change` replaces members of the host the module is given, in place: a host that lacks a hook,
-- steps that throw, a save that answers what the spec wants.
local KuraTypes = require("../../src/KuraTypes")
local ModuleBenchTypes = require("./ModuleBenchTypes")
local TransactionTypes = require("../../modules/transactions/TransactionTypes")
local createCoinsGame = require("../../src/testing/createCoinsGame")
local createMemoryWorld = require("../../src/testing/createMemoryWorld")
local hostOf = require("../../src/core/store/hostOf")
local registerTransactions = require("../../modules/transactions/registerTransactions")

local function createTransactionBench(change: ((host: KuraTypes.Host) -> ())?): ModuleBenchTypes.TransactionBench
    local world = createMemoryWorld()
    local game = createCoinsGame(world, "a")
    local store = game.store
    local host = table.clone(hostOf(store))
    if change ~= nil then
        change(host)
    end
    local keys: { [string]: unknown } = {}
    local calls = { update = 0, remove = 0, read = 0 }
    local decisions: TransactionTypes.DecisionStore = {
        update = function(id: string, transform: (stored: unknown) -> unknown)
            calls.update += 1
            local value = transform(keys[id])
            if value ~= nil then
                keys[id] = value
            end
        end,
        remove = function(id: string)
            calls.remove += 1
            keys[id] = nil
        end,
        read = function(id: string): unknown
            calls.read += 1
            return keys[id]
        end,
    }
    local transactions, state = registerTransactions(host, { decisions = decisions })
    return {
        world = world,
        store = store,
        host = host,
        transactions = transactions,
        state = state,
        decisions = decisions,
        keys = keys,
        calls = calls,
        balance = game.balance,
        coins = game.coins,
        load = function(id: KuraTypes.Id): KuraTypes.Session
            local loaded = store.loadAsync(id)
            if not loaded.ok then
                error(`the record of {id} did not load: {loaded.reason}`, 0)
            end
            return loaded.value
        end,
        spend = function(id: KuraTypes.Id, amount: number): KuraTypes.OperationStep
            return transactions.step(id, game.spend, amount)
        end,
        earn = function(id: KuraTypes.Id, amount: number): KuraTypes.OperationStep
            return transactions.step(id, game.earn, amount)
        end,
    }
end

return createTransactionBench
