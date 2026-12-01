-- The entry of the transactions module (requirements T2, T6): trades between records, all or
-- nothing. A game requires this folder, never a file inside it.
local TransactionTypes = require("@self/TransactionTypes")
local createTransactions = require("@self/createTransactions")
local sweepTransactions = require("@self/sweepTransactions")

export type Transactions = TransactionTypes.Transactions
export type Config = TransactionTypes.Config
export type Limits = TransactionTypes.Limits
export type DecisionStore = TransactionTypes.DecisionStore
export type Outcome = TransactionTypes.Outcome
export type SweepPorts = TransactionTypes.SweepPorts
export type SweepReport = TransactionTypes.SweepReport

return table.freeze({
    createTransactions = createTransactions,
    -- For a tool: clears orphan transactions (T6).
    sweepTransactions = sweepTransactions,
})
