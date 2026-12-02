-- Types of the audit module (design 11.5, requirements A4, I2, I5).
local Kura = require("./roblox_packages/Kura")

export type Id = Kura.Id
export type Cleanup = Kura.Cleanup

-- What an applied operation moved, as the core tells its listeners: with the record, the session,
-- the other record of a transfer and the totals after.
export type Applied = Kura.Applied

-- One operation, as the audit keeps it. Source, destination and amounts read from three fields:
-- for each total of `deltas`, a positive difference went from `counterpart` to `record` and a
-- negative one from `record` to `counterpart`. With no counterpart the value was created or
-- destroyed by the operation (earned, bought, spent).
export type OperationEvent = {
    operation: string,
    category: string?,
    -- The id the operation was applied to, and the record it names: "<kind>/<key>".
    id: Id,
    record: string,
    deltas: { [string]: number },
    -- The amounts of the slice after the operation, by valuable name. Absent from an event a module
    -- could not give them for.
    balances: { [string]: number }?,
    -- Valuable name -> the unique ids that came in, and that went out, sorted (design 35.7).
    uniquesIn: { [string]: { string } },
    uniquesOut: { [string]: { string } },
    -- The other record of a transfer or of a transaction.
    counterpart: string?,
    once: string?,
    session: string?,
    build: string,
    server: string,
    at: number,
}

-- What the module adds to an applied operation to make its event.
export type EventContext = {
    -- From the settings of the audit, by operation name (`Config`).
    category: string?,
    once: string?,
    build: string,
    server: string,
    at: number,
}

-- Events handed to a sink at once. `sequence` counts the batches of one server from 1, so a
-- collector that receives 1, 2 and 4 knows one batch is missing. `dropped` counts the events
-- this server could not keep since the batch before: holes inside the sequence.
export type Batch = {
    server: string,
    build: string,
    sequence: number,
    dropped: number,
    events: { OperationEvent },
}

-- Where the batches go. `send` may yield and may raise: a batch that raises, or is not answered
-- for in time, is counted as lost and never sent again.
export type Sink = {
    send: (batch: Batch) -> (),
}

-- The services the module runs on, as plain functions and values: each is a member of the
-- core's `Services` (`clocks.time`, `tasks.spawn`, `tasks.delay`, `tasks.wait`, `report.warn`,
-- `report.count`, `server.jobId`, `server.build`). They are not taken as the tables of the core,
-- so a member the core adds to one of them changes nothing here.
export type Ports = {
    time: () -> number,
    spawn: (fn: () -> ()) -> (),
    -- Returns its cancel.
    delay: (seconds: number, fn: () -> ()) -> () -> (),
    wait: (seconds: number) -> number,
    warn: (message: string) -> (),
    count: (name: string, amount: number) -> (),
    server: string,
    build: string,
}

export type Config = {
    flushSeconds: number?,
    batchEvents: number?,
    bufferEvents: number?,
    -- Operation name -> what the analytics call its transaction: "Gameplay", "Shop". An operation
    -- not listed has no category (the analytics sink logs it as gameplay).
    category: { [string]: string }?,
    -- Operation name -> the id that names one application of it, from its arguments: a receipt,
    -- an order. Carried by the event, so a collector can tell a replay; one that raises gives none.
    once: { [string]: (args: any) -> string }?, -- any: the arguments of each operation have their own type, which a map by name cannot carry
}

export type Stats = {
    -- Events given to the audit, by the core or by a module.
    emitted: number,
    -- Events in the batches the sink answered for.
    sent: number,
    -- Events that never reached a batch: the buffer was full, or the event could not be built.
    dropped: number,
    -- Batches the sink raised on or did not answer for, and the events they carried.
    lostBatches: number,
    lostEvents: number,
    -- Events waiting for a batch.
    waiting: number,
}

export type Audit = {
    -- Adds an event. Never yields, never raises, makes no request. For the modules whose events
    -- the core does not see: a delivery, a transaction, a support order.
    emit: (event: OperationEvent) -> (),
    -- Hands what is waiting to the sink now, without waiting for the period.
    flush: () -> (),
    stats: () -> Stats,
    -- Stops listening and flushing. What is waiting is not sent.
    stop: () -> (),
}

-- AnalyticsService, as the default sink uses it: logs an economy event for a player of this
-- server, and nothing for one who left (`Enum.AnalyticsEconomyFlowType[flow]`).
export type Analytics = {
    logEconomyEvent: (
        userId: number,
        flow: "Source" | "Sink",
        currency: string,
        amount: number,
        endingBalance: number,
        transactionType: string,
        itemSku: string?
    ) -> (),
}

-- One call of `logEconomyEvent`.
export type EconomyCall = {
    userId: number,
    flow: "Source" | "Sink",
    currency: string,
    amount: number,
    endingBalance: number,
    transactionType: string,
    itemSku: string?,
}

export type AnalyticsConfig = {
    -- Total name -> currency name. A total that is not listed is not logged: the platform
    -- accepts five currency names per experience. Every total under its own name when absent.
    currencies: { [string]: string }?,
    -- The SKU to log an event with. The platform accepts a hundred per experience.
    skuOf: ((event: OperationEvent) -> string?)?,
    -- AnalyticsService to log to. Absent: the one of the engine the script runs on; a spec in Lune,
    -- where there is no engine, gives a fake.
    analytics: Analytics?,
}

return nil
