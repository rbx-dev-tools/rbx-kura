-- The public types of the library (design 9.1): what a game names when it declares a slice or an
-- operation and when it reads a result.
local LibraryTypes = require("./libraries/LibraryTypes")
local NamingTypes = require("./core/naming/NamingTypes")

-- A user id, or the id of another kind of record (a world key).
export type Id = number | string
export type Cleanup = LibraryTypes.Cleanup
export type Signal<T...> = LibraryTypes.Signal<T...>

-- Reasons a refusal carries: "NotLoaded", "Releasing", "Closing", "Refused" (the edit or the
-- operation returned nil; `detail` is its result), "Frozen", "Invalid", "TooLarge",
-- "SeveralRecords", and for a load "Cancelled", "Timeout", "Corrupt", "NewerData",
-- "MigrationFailed", "Erased".
export type Result<R> = { ok: true, value: R } | { ok: false, reason: string, detail: unknown? }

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
    -- Refuses a buffer in the stored value of the slice. Off by default: a data store keeps the
    -- bytes of a buffer, but a tool that reads the stored JSON then sees base64.
    refuseBuffers: boolean?,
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
-- of an old visit can never release the session of a new one.
export type Session = { id: Id, sessionId: string }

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
    -- Deep-freezes every value handed out, so a change in place raises. On by default, in Studio
    -- and in production alike (docs/values.md measures the cost); false turns it off.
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
    loadAsync: (id: Id, cancelled: (() -> boolean)?) -> Result<Session>,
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
}

return nil
