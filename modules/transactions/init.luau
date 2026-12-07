-- The transactions module of Kura, a package of its own (docs/installation.md).
-- Trades between records this server holds, all or nothing (T2).
-- A game installs it only if it wants it, and turns it on with `create`, given the instance of
-- the core, before any player is loaded:
--
--   local Transactions = require(ServerStorage.Packages.Transactions)
--   local transactions = Transactions.create(store)
--
-- The types a game names are exported here; the module's other types are its own, outside
-- the 1.0 promise. The module reaches the core only through the entry of Kura, as a
-- third-party plug-in would (design 11.1).
local TransactionTypes = require("@self/TransactionTypes")
local createTransactions = require("@self/createTransactions")
local sweepTransactionsAsync = require("@self/sweepTransactions")

export type DecisionStore = TransactionTypes.DecisionStore
export type Outcome = TransactionTypes.Outcome
export type Prepared = TransactionTypes.Prepared
export type PastTrade = TransactionTypes.PastTrade
export type TradesView = TransactionTypes.TradesView
export type Config = TransactionTypes.Config
export type Transactions = TransactionTypes.Transactions
export type SweepResult = TransactionTypes.SweepResult
export type SweepReport = TransactionTypes.SweepReport

return table.freeze({
    -- Trades between records this server holds, all or nothing (T2).
    create = createTransactions,
    -- For a tool: clears orphan transactions (T6).
    sweepTransactionsAsync = sweepTransactionsAsync,
})
