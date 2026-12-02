-- Types of the orders module (design 33.1): what an admin, a tool or a system (an event reward, a
-- compensation, a code, a refund) asks of a record it does not hold, and the owner applies once
-- (requirements T3, X4, T6).
--
-- The module is a plug-in of the core and knows it only through `PlayerDataTypes.Host` (design
-- 11.1). Sessions, results and reasons are the core's types; what is declared here is the
-- module's own.
local PlayerDataTypes = require("../../PlayerDataTypes")
local RecordTypes = require("../../core/record/RecordTypes")

-- What an order does. "apply": runs a named operation on the record, all or nothing. "hold":
-- stops value moving out of the record (`canMoveValue` false, reason "OnHold"). "lift": ends the
-- hold.
export type OrderKind = "apply" | "hold" | "lift"

-- What a caller asks for.
export type OrderRequest = {
    kind: OrderKind,
    -- Who sends it: an admin, a tool, a system ("refunds", "eventRewards"). The per-sender quota
    -- counts on it, and a tool shows it.
    by: string,
    -- For "apply": the name of a declared operation, and what it is given. Storable values only.
    operation: string?,
    args: unknown?,
    -- Text for people: why the order was sent.
    note: string?,
}

-- One order as the key holds it in `meta.orders`, by its id.
export type SupportOrder = {
    kind: OrderKind,
    by: string,
    operation: string?,
    args: unknown?,
    note: string?,
    -- The purchase a refund takes back (T6): the order is refused with "NotGranted" when the
    -- record never granted it.
    purchase: string?,
    -- Counted from 1 in the zone by the write that adds it: the owner applies the orders it
    -- finds in this order, so a hold and its lift keep their sequence.
    seq: number,
}

-- An order the owner could not apply: kept with its reason so a tool reads it, and done, so it is
-- never tried again.
export type RefusedOrder = {
    order: SupportOrder,
    reason: PlayerDataTypes.Reason,
    -- The order of arrival among the orders done, for the bound of the zone.
    number: number,
}

-- The hold of a record: the order that set it.
export type Hold = { order: string, by: string, note: string? }

-- What a tool reads of a record's orders.
export type OrdersView = {
    -- In the key, not yet applied, by id.
    pending: { [string]: SupportOrder },
    -- Refused by the owner, the most recent, by id.
    refused: { [string]: RefusedOrder },
    hold: Hold?,
}

-- A refund of a purchase (T6): what the refund webhook hands to the tool that sends it.
export type Refund = {
    -- The purchase id the receipts module recorded at the grant.
    purchase: string,
    -- The operation that takes the purchase back, and what it is given.
    operation: string,
    args: unknown?,
    by: string,
    note: string?,
}

export type Limits = {
    maxPending: number,
    maxPerSender: number,
    maxBytes: number,
}

export type Config = {
    maxPending: number?,
    maxPerSender: number?,
    maxBytes: number?,
}

-- What the placing transform decided on one value.
export type PlaceDecision = "Added" | "AlreadyThere" | "AlreadyDone" | "Full" | "Erased" | RecordTypes.Problem

export type PlaceSeen = {
    -- What the last run decided. Nil when the transform never ran.
    decision: PlaceDecision?,
    -- The error of a run that threw.
    problem: string?,
}

-- What the owner did with one order: applied, refused for good, or left for later.
export type ApplyOutcome = "Applied" | "Refused" | "Later"

export type State = {
    host: PlayerDataTypes.Host,
    limits: Limits,
    -- The sessions an order is being applied to now: the hold of the module lets support's own
    -- orders through (design 33.1).
    applying: { [PlayerDataTypes.Session]: boolean },
}

export type Orders = {
    -- Adds an order to the record of `id`, held here, on another server or by nobody, by one
    -- conditional write that touches nothing else. Yields. "Duplicate" when the id is in the
    -- record already, pending or done: a retry of a call that failed lands here, so it counts as
    -- placed. "TooMany" at the quota, "TooLarge", "Invalid", "Erased", "Corrupt", "WrongKind",
    -- "SaveFailed" when the write failed or could not be confirmed (try again with the same id).
    place: (id: PlayerDataTypes.Id, order: OrderRequest, orderId: string) -> PlayerDataTypes.Result<nil>,
    -- The order a refund ends as (T6), with the id "refund/<purchase>": a refund delivered twice
    -- is one order. Yields, and answers as `place`.
    refund: (id: PlayerDataTypes.Id, refund: Refund) -> PlayerDataTypes.Result<nil>,
    -- What the key holds of the record's orders, from a fresh read. Yields. "ReadFailed",
    -- "Corrupt", "WrongKind". A record that does not exist has no order.
    list: (id: PlayerDataTypes.Id) -> PlayerDataTypes.Result<OrdersView>,
}

return nil
