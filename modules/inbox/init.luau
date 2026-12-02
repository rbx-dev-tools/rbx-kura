-- The inbox module of Kura, a package of its own (docs/installation.md).
-- Gifts and every other transfer from one record to another, through the inbox (T3).
-- A game installs it only if it wants it, and turns it on with `create`, given the instance of
-- the core, before any player is loaded:
--
--   local Inbox = require(ServerStorage.Packages.Inbox)
--   local inbox = Inbox.create(store)
--
-- Every type of `InboxTypes.luau` is named through this entry. The module reaches the core only
-- through the entry of Kura, as a third-party plug-in would (design 11.1).
local InboxTypes = require("@self/InboxTypes")
local createInbox = require("@self/createInbox")
local sweepOutboxAsync = require("@self/sweepOutbox")

export type Delivery = InboxTypes.Delivery
export type OperationRef = InboxTypes.OperationRef
export type TransferDefinition = InboxTypes.TransferDefinition
export type Transfer = InboxTypes.Transfer
export type Limits = InboxTypes.Limits
export type Config = InboxTypes.Config
export type DepositOutcome = InboxTypes.DepositOutcome
export type DeliveryAnswer = InboxTypes.DeliveryAnswer
export type DepositDecision = InboxTypes.DepositDecision
export type CreditOutcome = InboxTypes.CreditOutcome
export type Source = InboxTypes.Source
export type State = InboxTypes.State
export type Inbox = InboxTypes.Inbox
export type DepositSeen = InboxTypes.DepositSeen
export type Swept = InboxTypes.Swept

return table.freeze({
    -- Gifts and every other transfer from one record to another, through the inbox (T3).
    create = createInbox,
    -- For a tool: delivers what an outbox left behind (T3).
    sweepOutboxAsync = sweepOutboxAsync,
})
