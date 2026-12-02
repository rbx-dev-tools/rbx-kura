-- The transactions module of Kura, a package of its own (docs/installation.md).
-- Trades between records this server holds, all or nothing (T2).
-- A game installs it only if it wants it, and turns it on with `create`, given the instance of
-- the core, before any player is loaded:
--
--   local Transactions = require(ServerStorage.Packages.Transactions)
--   local transactions = Transactions.create(store)
--
-- Every type of `TransactionTypes.luau` is named through this entry. The module reaches the core only
-- through the entry of Kura, as a third-party plug-in would (design 11.1).
local TransactionTypes = require("@self/TransactionTypes")
local createTransactions = require("@self/createTransactions")
local sweepTransactionsAsync = require("@self/sweepTransactions")

export type OperationRef = TransactionTypes.OperationRef
export type Grouped = TransactionTypes.Grouped
export type DecisionStore = TransactionTypes.DecisionStore
export type DecisionState = TransactionTypes.DecisionState
export type Decision = TransactionTypes.Decision
export type Outcome = TransactionTypes.Outcome
export type Prepared = TransactionTypes.Prepared
export type Recorded = TransactionTypes.Recorded
export type Zone = TransactionTypes.Zone
export type Memory = TransactionTypes.Memory
export type Phase = TransactionTypes.Phase
export type Hold = TransactionTypes.Hold
export type Run = TransactionTypes.Run
export type Limits = TransactionTypes.Limits
export type State = TransactionTypes.State
export type Config = TransactionTypes.Config
export type Transactions = TransactionTypes.Transactions
export type SweepPorts = TransactionTypes.SweepPorts
export type SweepResult = TransactionTypes.SweepResult
export type SweepReport = TransactionTypes.SweepReport

return table.freeze({
    -- Trades between records this server holds, all or nothing (T2).
    create = createTransactions,
    -- For a tool: clears orphan transactions (T6).
    sweepTransactionsAsync = sweepTransactionsAsync,
})
