-- Types of the transactions module (design 11.4): a change to several records that happens in all
-- of them or in none (requirements T2, T6). In version 1 every participant is a record the
-- coordinating server holds.
--
-- The module is a plug-in of the core and knows it only through `Host`. Every member of `Host`
-- but one has the name and the shape of the same member of the core's plug-in interface (design
-- 11.1); `steps` is the one thing the module needs that the interface does not have yet. The
-- decision key lives outside the records, behind `DecisionStore`, because the data store port of
-- the core has no removal.
local LibraryTypes = require("../../libraries/LibraryTypes")
local ServiceTypes = require("../../core/services/ServiceTypes")

export type Id = number | string
export type SaveOutcome = "Saved" | "NotOwned" | "Failed" | "Unknown"

-- `PlayerDataTypes.Result` of the core, under the same shape.
export type Result<R> = { ok: true, value: R } | { ok: false, reason: string, detail: unknown? }

export type PendingStatus = "pending" | "done" | "failed" | "unresolved"

-- The observable state of something that crosses a key (requirement A6).
export type Pending<R> = {
    id: string,
    status: () -> PendingStatus,
    result: () -> Result<R>?,
    -- Yields until it settles.
    await: () -> Result<R>,
    -- Calls `listener` once it settles, at once when it already has.
    settled: (listener: (result: Result<R>) -> ()) -> LibraryTypes.Cleanup,
}

-- A pending with the function that settles it, for whoever made it.
export type PendingControl<R> = {
    pending: Pending<R>,
    -- Settles once; later calls do nothing.
    settle: (status: PendingStatus, result: Result<R>) -> (),
}

-- This server's hold on one record, as much of it as the module reads.
export type Session = { sessionId: string, record: string }

-- Any handle that carries the name of a declared operation: the core's `Operation<A, R>` does.
export type OperationRef = { name: string }

-- One operation of a transaction, as the game writes it: on which record, which one, with what.
-- The shape of the `Step` of the core, so `playerData.step` makes one as well.
export type Step = { id: Id, operation: string, args: unknown }

-- The same once it is bound to a record: the stored shape, a name and what the operation is given.
export type NamedStep = { operation: string, args: unknown }

-- What a run of steps on one session answered.
export type Tried = {
    ok: boolean,
    -- When not ok: a reason of design 9.1 ("Frozen", "Refused", "Busy", "Closing"...),
    -- "UnknownOperation" for a name this build does not declare, "Raised" when one threw.
    reason: string?,
    detail: unknown?,
    -- The keys of the slices the steps touch, sorted.
    slices: { string },
}

-- What a plug-in is told about the save its zone is merged into: the zones of the session as
-- they were when the snapshot was taken, by name.
export type SaveContext = { memory: { [string]: unknown } }

-- The plug-in interface of design 11.1, as much of it as this module fills.
export type Plugin = {
    name: string,
    zones: { string },
    -- Pure, never yields. Runs inside write 2, as many times as the service runs the transform.
    merge: (zone: string, stored: unknown, memory: unknown, save: SaveContext) -> unknown,
    -- After a write 2 whose call ended, with the zones as its last transform saw them.
    afterSave: (session: Session, outcome: SaveOutcome, seen: { [string]: unknown }, save: SaveContext) -> (),
    -- During a load, after write 1 and before `loaded`. May yield. False fails the load.
    resolveOnLoad: (session: Session, seen: { [string]: unknown }) -> boolean,
    -- A reason to refuse value exits, for the whole record (`slice` nil) or for one slice.
    exitBlocked: (session: Session, slice: string?) -> string?,
    -- Before the releases of a shutdown. May yield, a few seconds at most.
    beforeClose: () -> (),
}

-- Where a record is stored.
export type Place = { store: string, key: string }

-- Everything the module asks of the core.
export type Host = {
    services: ServiceTypes.Services,
    register: (plugin: Plugin) -> (),
    -- The record of an id, "<kind>/<key>", and where a record is stored.
    recordOf: (id: Id) -> string,
    locate: (record: string) -> Place?,
    -- The session this server holds on a record, from `loaded` until a release is asked for.
    sessionOf: (record: string) -> Session?,
    -- Whether that very session still holds its record: from `resolveOnLoad` until its end.
    isHeld: (session: Session) -> boolean,
    exitsOpen: (session: Session) -> boolean,
    -- Calls `listener` when a session ends, however it ends.
    ended: (listener: (session: Session) -> ()) -> LibraryTypes.Cleanup,
    -- The zones of a session in memory: values replaced as a whole, never changed in place.
    zone: (session: Session, name: string) -> unknown,
    setZone: (session: Session, name: string, value: unknown) -> (),
    -- Yields. The outcome of a save whose snapshot is taken after the call.
    save: (session: Session) -> SaveOutcome,
    -- NOT IN THE CORE'S INTERFACE YET. Runs named operations on the memory of a session, all or
    -- nothing, never yields, never raises. With `commit` false nothing is kept: the answer says
    -- whether the steps would be accepted now and which slices they touch. `counterpart` is the
    -- other record, for the listeners of `applied`. The core's `applySteps` is this function but
    -- for the trial.
    steps: (session: Session, steps: { NamedStep }, commit: boolean, counterpart: string?) -> Tried,
    -- The first reason a plug-in gives to refuse what goes through a channel now (a switch).
    allow: ((session: Session, channel: string) -> string?)?,
    -- True once the shutdown began.
    closing: (() -> boolean)?,
}

-- The decision key of each transaction, by transaction id: one store, written by compare and set.
-- Every call yields and may throw, as the service does.
export type DecisionStore = {
    -- `UpdateAsync`: `transform` is pure, may run several times, and returning nil writes nothing.
    update: (id: string, transform: (stored: unknown) -> unknown) -> (),
    -- `RemoveAsync`.
    remove: (id: string) -> (),
    -- What the service holds now, never a cached value.
    read: (id: string) -> unknown,
}

export type DecisionState = "committed" | "aborted"

-- The stored shape of a decision key (design 11.4).
export type Decision = {
    state: DecisionState,
    -- Record names, sorted.
    participants: { string },
    acknowledged: { [string]: boolean },
    -- The server that decided, and its wall clock then: for people and tools, never compared.
    by: string,
    at: number,
}

-- What a record keeps of a transaction it resolved.
export type Outcome = "applied" | "aborted"

-- The future state of one participant, stored beside the current one: the steps that make it
-- from the slices they reserve. Stored as steps and not as values so that a credit merged into a
-- reserved slice meanwhile is kept (spec/broken/Transfer_MergeDuringPending).
export type Prepared = {
    id: string,
    participants: { string },
    steps: { NamedStep },
    -- The slices reserved until the decision.
    slices: { string },
    by: string,
    at: number,
}

export type Recorded = { outcome: Outcome, n: number }

-- The zone `tx` of a record, as the key holds it.
export type Zone = {
    pending: Prepared?,
    -- The last outcomes, by transaction id. `n` orders them: the oldest are dropped first.
    resolved: { [string]: Recorded },
    -- How many outcomes this record ever recorded.
    count: number,
}

-- The same zone in the memory of a session: what the key held at the last saved write, and what
-- the next write is asked to do. `prepare` and `resolve` are never stored.
export type Memory = {
    pending: Prepared?,
    resolved: { [string]: Recorded },
    count: number,
    prepare: Prepared?,
    resolve: { id: string, outcome: Outcome }?,
}

-- One participant of a transaction this server is working on: the reservation of its slices.
export type Hold = {
    session: Session,
    prepared: Prepared,
    -- True once a save may have carried the prepare.
    sent: boolean,
    -- True while the module applies its own steps: the reservation does not stop them.
    applying: boolean,
    -- The decision, once known, until the record is resolved.
    decided: DecisionState?,
    -- True once the resolution is in memory: the steps applied, the next write asked to record it.
    asked: boolean,
    -- What a saved write of the session found or recorded for the transaction.
    found: Outcome?,
    -- The transaction it belongs to, when this server coordinates it.
    run: Run?,
}

-- One transaction this server coordinates.
export type Run = {
    id: string,
    participants: { string },
    holds: { Hold },
    control: PendingControl<nil>,
    -- True once the `Pending` settled.
    reported: boolean,
    -- True once the coordinator acknowledged what it resolved: a record resolved later is
    -- acknowledged on its own.
    finished: boolean,
}

export type Limits = {
    channel: string,
    abortSeconds: number,
    outcomesKept: number,
    maxParticipants: number,
}

export type State = {
    host: Host,
    decisions: DecisionStore,
    raise: (message: string) -> (),
    limits: Limits,
    -- By session id.
    holds: { [string]: Hold },
    -- Transactions started here.
    started: number,
    -- Transactions whose coordinator thread has not finished.
    active: number,
}

export type Config = {
    decisions: DecisionStore,
    -- The switch that closes transactions (X1). "trades" when absent.
    channel: string?,
    abortSeconds: number?,
    outcomesKept: number?,
    maxParticipants: number?,
}

export type Transactions = {
    -- One step, for the list `transact` takes.
    step: (id: Id, operation: OperationRef, args: unknown) -> Step,
    -- All the steps or none of them. Never yields: the `Pending` settles later.
    transact: (steps: { Step }) -> Pending<nil>,
    -- What the records of a transaction hold about it, read fresh. Yields. For a transaction that
    -- settled as `unresolved`.
    outcome: (id: string, ids: { Id }) -> Outcome?,
    -- Whether a transaction reserves a slice of a held record now.
    busy: (id: Id, slice: string?) -> boolean,
}

-- What the sweep of orphan transactions works with (requirement T6): the decision keys, and a
-- short session on a record through the normal load of a host this module is registered on.
export type SweepPorts = {
    decisions: DecisionStore,
    -- Loads a record and takes its session. Yields. Nil with "Erased" for an erased record; nil
    -- with any other reason when the record cannot be taken now (a live server holds it).
    open: (record: string) -> (Session?, string?),
    -- Saves and releases. Yields.
    close: (session: Session) -> (),
    zone: (session: Session, name: string) -> unknown,
    wait: (seconds: number) -> number,
}

export type SweepReport = {
    -- Decision keys removed, left for a later sweep, and absent when read.
    removed: { string },
    left: { string },
    absent: { string },
}

return nil
