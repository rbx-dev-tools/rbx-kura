-- Types of the audit module (design 11.5, requirements A4, I2, I5).
local PluginTypes = require("../PluginTypes")

export type Id = PluginTypes.Id
export type Cleanup = () -> ()

-- What an applied operation moved: the same shape as `Applied` of the core's public types.
export type Applied = {
    id: Id,
    operation: string,
    category: string?,
    slice: string,
    -- Total name -> difference.
    deltas: { [string]: number },
    uniquesIn: { string },
    uniquesOut: { string },
    once: string?,
}

-- One operation, as the audit keeps it. Source, destination and amounts read from three fields:
-- for each total of `deltas`, a positive difference went from `counterpart` to `record` and a
-- negative one from `record` to `counterpart`. With no counterpart the value was created or
-- destroyed by the operation (earned, bought, spent).
export type OperationEvent = {
    operation: string,
    category: string?,
    -- The id the operation was applied to, and the record it names: "<store>/<key>".
    id: Id,
    record: string,
    deltas: { [string]: number },
    -- The totals of the slice after the operation, when the game can give them.
    balances: { [string]: number }?,
    uniquesIn: { string },
    uniquesOut: { string },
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
    record: string,
    session: string?,
    balances: { [string]: number }?,
    counterpart: string?,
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

-- What the module needs from the instance made by `createPlayerData`, as flat functions: a game
-- builds it in a few lines.
--
--   plug        registers a plug-in (missing from the core, design 11.1)
--   onApplied   `playerData.signals.applied.connect`
--   recordOf    from `playerData.nameOf(id)`: "<store>/<key>"
--   sessionOf   the session id that holds the record, when the core can say
--   balancesOf  the totals of a slice of a record, now. Called inside the `applied` signal, so
--               "now" is right after the operation. Without it the analytics sink has no ending
--               balance and logs nothing.
export type Host = {
    plug: (plugin: PluginTypes.Plugin) -> (),
    onApplied: (listener: (applied: Applied) -> ()) -> Cleanup,
    recordOf: (id: Id) -> string,
    sessionOf: ((id: Id) -> string?)?,
    balancesOf: ((id: Id, slice: string) -> { [string]: number }?)?,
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

-- AnalyticsService, as much of it as the default sink uses. A game gives a table that looks the
-- player up and calls `AnalyticsService:LogEconomyEvent(player,
-- Enum.AnalyticsEconomyFlowType[flow], currency, amount, endingBalance, transactionType, itemSku)`;
-- it does nothing for a player who left.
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
    -- `report.warn` and `report.count` of the core's services.
    warn: ((message: string) -> ())?,
    count: ((name: string, amount: number) -> ())?,
}

return nil
