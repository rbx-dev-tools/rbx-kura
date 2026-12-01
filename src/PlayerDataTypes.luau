-- The public types of the library (design 9.1): what a game names when it declares a slice or an
-- operation and when it reads a result.
local LibraryTypes = require("./libraries/LibraryTypes")
local NamingTypes = require("./core/naming/NamingTypes")
local ServiceTypes = require("./core/services/ServiceTypes")

-- A user id, or the id of another kind of record (a world key).
export type Id = number | string
export type Cleanup = LibraryTypes.Cleanup
export type Signal<T...> = LibraryTypes.Signal<T...>

-- Reasons a refusal carries: "NotLoaded", "Releasing", "Closing", "Refused" (the edit or the
-- operation returned nil; `detail` is its result), "Frozen", "Invalid", "TooLarge",
-- "SeveralRecords", what a plug-in closes the exits with ("Closed"), and for a load "Cancelled",
-- "Timeout", "Corrupt", "NewerData", "MigrationFailed", "Erased", "Unresolved" (a plug-in).
export type Result<R> = { ok: true, value: R } | { ok: false, reason: string, detail: unknown? }

export type PendingStatus = "pending" | "done" | "failed" | "unresolved"

-- The observable state of something that crosses a key (requirement A6): a transfer, a
-- transaction. The modules make them; the core has nothing that crosses a key.
export type Pending<R> = {
    id: string,
    status: () -> PendingStatus,
    result: () -> Result<R>?,
    -- Yields until it settles.
    await: () -> Result<R>,
    -- Calls `listener` once it settles, at once when it already has.
    settled: (listener: (result: Result<R>) -> ()) -> Cleanup,
}

-- A pending with the function that settles it, for the module that made it.
export type PendingControl<R> = {
    pending: Pending<R>,
    -- Settles once; later calls do nothing.
    settle: (status: PendingStatus, result: Result<R>) -> (),
}

-- What a save did (requirement E1). `Failed` cannot have landed; `Unknown` may have.
export type SaveOutcome = "Saved" | "NotOwned" | "Failed" | "Unknown"

-- A migration of one slice, named once and for all. `down` is the way back that the two-step
-- activation of requirement S3 needs; version 1 of the core applies every migration at once.
export type Migration = { name: string, up: (old: unknown) -> unknown, down: ((new: unknown) -> unknown)? }

-- Two pure functions with no Roblox API, so the same file decodes the slice in a Lune tool (S4).
export type Codec<T> = { encode: (value: T) -> unknown, decode: (stored: unknown) -> T }

export type SliceDefinition<T> = {
    key: string,
    default: T,
    -- What a new profile starts with in Studio, instead of `default`.
    studio: T?,
    -- Inferred from `default` when absent.
    validate: ((value: unknown) -> boolean)?,
    -- The quantities that are value: lowering one is a value exit (A3).
    totals: { [string]: (data: T) -> number }?,
    -- The ids of the unique items held (I1): dropping one is a value exit.
    uniques: ((data: T) -> { [string]: boolean })?,
    migrations: { Migration }?,
    codec: Codec<T>?,
    -- The largest encoded size of the slice, in bytes (E7).
    maxBytes: number?,
}

-- The typed handle of a declared slice. `default` only carries the type: the registry of the
-- instance holds the declaration.
export type Slice<T> = { key: string, default: T }

export type OperationDefinition<T, A, R> = {
    -- Unique in the game, "Feature.verb".
    name: string,
    slice: Slice<T>,
    -- Pure. Nil refuses, and the second result then says why.
    run: (data: T, args: A) -> (T?, R),
    -- For analytics: "Gameplay", "Shop"...
    category: string?,
    -- An id that names one application of the operation. The core hands it to the listeners of
    -- `applied`; remembering it across saves is the work of the module that needs it (receipts,
    -- inbox), so the core alone refuses no duplicate.
    once: ((args: A) -> string)?,
}

-- The typed handle of a declared operation. `sample` is never set: it only carries the types of
-- the arguments and of the result.
export type Operation<A, R> = { name: string, slice: string, sample: ((args: A) -> R)? }

-- One operation to apply with others, all or nothing (`applyAll`).
export type Step = { id: Id, operation: string, args: unknown }

-- One hold of this server on one record. A release takes the session, not the id, so the handler
-- of an old visit can never release the session of a new one. One table per session: two handles
-- of the same session are the same table. `record` names the record, "<kind>/<key>".
export type Session = { id: Id, sessionId: string, record: string }

-- What an applied operation moved, measured from the declared totals and uniques (A4).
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
    -- The record and the session the operation was applied in.
    record: string,
    session: string,
    -- The other record of a transfer or of a transaction, when a module applied the operation.
    counterpart: string?,
    -- The declared totals of the slice after the operation.
    balances: { [string]: number },
}

export type Config = {
    -- A short prefix chosen by the game, and the version of its data (design 11.7).
    game: string,
    dataVersion: number,
    environment: NamingTypes.Environment?,
    place: number?,
    testRun: string?,
    -- A fresh read before every write that may commit (design 6.5). Off by default.
    freshReadBeforeWrite: boolean?,
    -- Deep-freezes every value handed out, so a change in place raises. On in Studio by default.
    freezeValues: boolean?,
    -- Refuses with an error a plain update that lowers a declared total (A3). On in Studio by
    -- default; elsewhere the update is applied and counted.
    strictUpdates: boolean?,
}

export type PlayerDataSignals = {
    loaded: Signal<Id>,
    saved: Signal<Id, SaveOutcome, number>,
    -- An `Unknown` save settled by what a later write read in the key (E1): `Saved` when that
    -- very revision was there, `Failed` when it can no longer land, and `Unknown` for good when
    -- a later revision replaced it before anyone could tell.
    saveResolved: Signal<Id, number, SaveOutcome>,
    -- The answer of `exitsOpen` changed (A9).
    exitsChanged: Signal<Id, boolean>,
    sessionLost: Signal<Id>,
    -- "Saved", "Requested" (another server asked for the record), "NotOwned" or "Unknown".
    released: Signal<Id, string>,
    applied: Signal<Applied>,
}

export type PlayerData = {
    slice: <T>(definition: SliceDefinition<T>) -> Slice<T>,
    operation: <T, A, R>(definition: OperationDefinition<T, A, R>) -> Operation<A, R>,

    -- Nil when no session is held. Never yields.
    read: <T>(id: Id, slice: Slice<T>) -> T?,
    -- `edit` returns the new value, or nil to change nothing. Never yields.
    update: <T>(id: Id, slice: Slice<T>, edit: (data: T) -> T?) -> Result<T>,
    apply: <A, R>(id: Id, operation: Operation<A, R>, args: A) -> Result<R>,
    step: <A, R>(id: Id, operation: Operation<A, R>, args: A) -> Step,
    -- One record, all or nothing, synchronous. The results of the steps, in order.
    applyAll: (steps: { Step }) -> Result<{ unknown }>,
    -- Whether value may leave the record now (A9).
    exitsOpen: (id: Id) -> boolean,

    -- These three yield.
    saveAsync: (id: Id) -> SaveOutcome,
    loadAsync: (id: Id, cancelled: (() -> boolean)?, mode: LoadMode?) -> Result<Session>,
    releaseAsync: (session: Session) -> SaveOutcome,

    -- `bind` is called for every session held and every session loaded later; what it returns is
    -- called when that session ends, for any reason.
    observe: (bind: (id: Id) -> Cleanup?) -> Cleanup,
    changed: <T>(slice: Slice<T>, listener: (id: Id, new: T, old: T, operation: string?) -> ()) -> Cleanup,
    -- `collect` is called when a save takes its snapshot; what it returns replaces the slice.
    beforeSave: <T>(slice: Slice<T>, collect: (id: Id, data: T) -> T?) -> Cleanup,
    signals: PlayerDataSignals,
    -- Where the record of an id lives (N1): the only way from an id to a store and a key.
    nameOf: (id: Id) -> NamingTypes.Name,
    -- What a module is built on (design 11.1). A game that loads no module never reads it.
    host: Host,
}

-- How a load treats a record another server holds (design 7.5). "ask", the default: the holder
-- is asked for its record, and gives it within a save period. "quiet": nothing is ever asked of
-- a holder. The load takes a record nobody holds, or one whose holder it watched stay still for
-- a whole lease and its margin, by a write conditional on that very holder; a holder that moves
-- ends it with "Held", and so does a session of this server on the record. This is the load of
-- a tool, which must never take a record from a server with players on it (requirement T6).
-- Like any load it creates the record of a key that holds nothing: a tool that must not reads
-- the key first.
export type LoadMode = "ask" | "quiet"

-- What one operation did to the memory of a session, for the module that applied it by name.
export type Moved = {
    ok: boolean,
    -- When not ok: a reason of `Result`, "UnknownOperation" for a name this build does not
    -- declare, "Raised" when the operation threw.
    reason: string?,
    detail: unknown?,
    -- The second result of the operation.
    value: unknown,
    deltas: { [string]: number },
    uniquesIn: { string },
    uniquesOut: { string },
    -- The declared totals of the slice after the operation.
    balances: { [string]: number },
}

-- One operation by its name, bound to a record: what a module stores of a step.
export type NamedStep = { operation: string, args: unknown }

-- What `host.steps` does with accepted steps. "trial": nothing is kept, nobody is told.
-- "decided": kept, and no plug-in is asked whether value may leave, an exit a prepare decided
-- earlier and a write made durable. Decided steps are run for one registered plug-in and only on
-- slices that plug-in reserves itself (its `changeBlocked` answers a reason for each): anything
-- else is refused with "NotReserved", so nothing moves value past a closed switch by asking for
-- it. The lease of the core is asked either way.
export type StepsMode = "trial" | "decided"

-- What a run of named steps on one session answered.
export type Tried = {
    ok: boolean,
    -- When not ok: a reason of `Result`, what a plug-in reserves a slice with ("Busy"),
    -- "PluginFailed" when the `changeBlocked` of a plug-in threw, "NotReserved" for decided steps
    -- on a slice their plug-in does not reserve, "UnknownOperation" for a name this build does
    -- not declare, "Raised" when one threw (the detail is then the error with its stack).
    reason: string?,
    detail: unknown?,
    -- The keys of the slices the steps touch, sorted. Empty when a name is not declared.
    slices: { string },
}

-- The write 2 the zones of a plug-in are merged into.
export type SaveContext = {
    session: Session,
    revision: number,
    -- Whether this save releases the record.
    releases: boolean,
    -- The zones of the session as they were when the snapshot was taken, by name. A merge reads
    -- these and never the live memory, which may have moved since.
    memory: { [string]: unknown },
    -- For `afterSave`: whether this call wrote the record. A save answers `Saved` without writing
    -- when the key already held this revision or a release of this session: the zones seen are
    -- then all the key holds. False while the transform runs.
    written: boolean,
}

-- A module, as the core sees it (design 11.1): the zones of `meta` it owns, and what it does at
-- each point the core calls it. The core knows nothing else about a module.
export type Plugin = {
    name: string,
    zones: { string },
    -- Pure, never yields. Runs inside write 2, and again whenever the service runs the transform
    -- again: what the zone becomes in this write, from the stored zone and the snapshot of memory.
    -- Nil removes the zone from the record. Required of a plug-in that owns a zone.
    merge: ((zone: string, stored: unknown, memory: unknown, save: SaveContext) -> unknown)?,
    -- After a write 2 whose call ended, with the zones as its last transform saw them (none when
    -- no transform spoke) and the snapshot it carried. The session is already out of the tables
    -- when the save ended it.
    afterSave: ((session: Session, outcome: SaveOutcome, seen: { [string]: unknown }, save: SaveContext) -> ())?,
    -- During a load, after write 1 and before `loaded`, with the zones the record held. May
    -- yield. False fails the load: the record is released as it was.
    resolveOnLoad: ((session: Session, seen: { [string]: unknown }) -> boolean)?,
    -- A reason to refuse value exits, for the whole record (`slice` nil) or for one slice.
    exitBlocked: ((session: Session, slice: string?) -> string?)?,
    -- A reason to refuse every change of one slice, whether or not value leaves: a reservation.
    -- Asked by every update, every operation and every `beforeSave` collector. A release waits
    -- a few seconds for a reserved slice that has collectors, so a reservation must end by
    -- itself. One that throws refuses the change with "PluginFailed".
    changeBlocked: ((session: Session, slice: string) -> string?)?,
    -- A reason to refuse what goes through a channel now: a closed switch, a rate limit.
    allow: ((session: Session, channel: string) -> string?)?,
    -- Before the releases of a shutdown. May yield, within a few seconds.
    beforeClose: (() -> ())?,
}

-- Everything a module asks of the core. Sessions are named by their handle, never by an id, so a
-- late call about an older session finds nothing.
export type Host = {
    services: ServiceTypes.Services,
    -- Where the game is developed (Studio, tests): a defect a module finds is a failure
    -- (`report.fail`), not only a count and a warning.
    strict: boolean,
    -- Before any record is loaded: a session loaded earlier never met the plug-in.
    register: (plugin: Plugin) -> (),
    -- Whether this core calls the member of `Plugin` of that name. A module that cannot keep its
    -- guarantees without a hook asks before it registers, and refuses a core that lacks it.
    supports: (hook: string) -> boolean,
    -- The record of an id, "<kind>/<key>", and where a record is stored. Nil for a name this
    -- game cannot place.
    recordOf: (id: Id) -> string,
    locate: (record: string) -> NamingTypes.Name?,
    -- The session this server holds on a record, from `loaded` until a release is asked for.
    sessionOf: (record: string) -> Session?,
    -- Whether that very session still holds its record: from `resolveOnLoad` until its end.
    isHeld: (session: Session) -> boolean,
    exitsOpen: (session: Session) -> boolean,
    -- Calls `listener` when a session a plug-in may have met ends, however it ends.
    ended: (listener: (session: Session) -> ()) -> Cleanup,
    -- The zones of a session in memory. A zone starts as the record held it at the load, is a
    -- value that is never changed in place, and is replaced as a whole, so the snapshot of a
    -- save is free. They work while `isHeld` is true.
    zone: (session: Session, name: string) -> unknown,
    setZone: (session: Session, name: string, value: unknown) -> (),
    -- Runs a named operation on the memory of a session, as `apply` does, and says what moved.
    -- `counterpart` is the other record of the transfer, for the listeners of `applied`.
    apply: (session: Session, operation: string, args: unknown, counterpart: string?) -> Moved,
    -- Runs named operations on the memory of a session, all or nothing. Never yields, never
    -- raises. The answer says whether the steps were accepted and which slices they touch. `by`
    -- is the plug-in the steps are run for, the very table it registered: "decided" needs it.
    steps: (
        session: Session,
        steps: { NamedStep },
        mode: StepsMode,
        counterpart: string?,
        by: Plugin?
    ) -> Tried,
    -- Yields. The outcome of a save whose snapshot is taken after the call.
    save: (session: Session) -> SaveOutcome,
    -- The first reason a plug-in gives to refuse what goes through a channel now, or nil.
    allow: (session: Session, channel: string) -> string?,
    -- True once the shutdown began.
    closing: () -> boolean,
}

return nil
