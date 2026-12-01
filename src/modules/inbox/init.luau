-- The entry of the inbox module (requirements T1, T3): gifts and deposits into another record,
-- delivered once. A game requires this folder, never a file inside it.
local InboxTypes = require("@self/InboxTypes")
local createInbox = require("@self/createInbox")
local sweepOutbox = require("@self/sweepOutbox")

export type Inbox = InboxTypes.Inbox
export type Config = InboxTypes.Config
export type Limits = InboxTypes.Limits
export type Transfer = InboxTypes.Transfer
export type TransferDefinition = InboxTypes.TransferDefinition
export type DepositOutcome = InboxTypes.DepositOutcome

return table.freeze({
    createInbox = createInbox,
    -- For a tool: delivers what an outbox left behind (T3).
    sweepOutbox = sweepOutbox,
})
