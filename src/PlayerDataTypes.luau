-- The public types of the library (design 9.1): what a game names when it declares a slice or an
-- operation and when it reads a result.
local ControlTypes = require("./core/control/ControlTypes")
local LibraryTypes = require("./libraries/LibraryTypes")
local NamingTypes = require("./core/naming/NamingTypes")
local RecordsTypes = require("./core/records/RecordsTypes")
local ResultTypes = require("./ResultTypes")
local ServiceTypes = require("./core/services/ServiceTypes")

-- A user id, a world id, or the id of a slot or a member record (`idOf`, N7).
export type Id = number | string
-- The kinds of records and what a record is about (N7): `idOf` and `subjectOf` go between a
-- subject and its id.
export type RecordKind = NamingTypes.RecordKind
export type Subject = NamingTypes.Subject
-- A record of a player in the index of their profile, and a player in the members of a world (N8).
export type ListedRecord = RecordsTypes.Listed
export type Member = RecordsTypes.Member
export type IndexState = RecordsTypes.IndexState
export type Cleanup = LibraryTypes.Cleanup
export type Signal<T...> = LibraryTypes.Signal<T...>

-- The answers of the library, defined in `ResultTypes.luau` and named from here: every reason a
-- call can fail with (A13), the one `Result`, what crosses a key (`Pending`), and what a save did.
export type Reason = ResultTypes.Reason
export type Result<R> = ResultTypes.Result<R>
export type Failure = ResultTypes.Failure
export type PendingStatus = ResultTypes.PendingStatus
export type Pending<R> = ResultTypes.Pending<R>
export type PendingControl<R> = ResultTypes.PendingControl<R>
export type TeleportRefusal = ResultTypes.TeleportRefusal
export type SaveOutcome = ResultTypes.SaveOutcome

-- One step of a slice's migration list (S2, design 30.2). Its position in the list is its version,
-- and the record keeps the version each slice is at: a step is never edited, removed or reordered.
-- A step has exactly one of `up` and `move`, checked at declaration. `up` takes the value at the
-- version before and returns the value at this version; pure, and given a copy. `label` is
-- optional and unique in its slice; it names the step in errors (S5), and a move of another slice
-- reads this slice right after it. `validate` checks the output of the step before the next step
-- runs (S5): a step with none is checked by the next one that has one, and the last by the slice's
-- own `validate`. `down` is the way back of the two-step deployment (S3), which the core does not
-- run yet (`rollout = "atOnce"`); a move cannot declare one.
--
-- A move (S6) takes data from other slices into this one. `reads` names, for each source slice, a
-- label of that slice (`"retired"` for a slice declared with `retiredSlice`), and `move` is given
-- this slice's value before the step (nil when the record did not hold the slice) and a copy of
-- each source exactly after its labelled step (nil when the record did not hold it). The source's
-- next step drops what moved. `totals`, on a move only, are measured on the sources and this
-- slice, by key, before the move and after the steps that drop what moved, and must give the same
-- numbers; `loses` names a total that may go down. A move into a slice that declares totals must
-- declare its own.
export type Migration = {
    label: string?,
    up: ((old: unknown) -> unknown)?,
    reads: { [string]: string }?,
    move: ((old: unknown, sources: { [string]: unknown }) -> unknown)?,
    down: ((new: unknown) -> unknown)?,
    validate: ((value: unknown) -> boolean)?,
    totals: { [string]: (slices: { [string]: unknown }) -> number }?,
    loses: { [string]: boolean }?,
}

-- Two pure functions with no Roblox API, so the same file decodes the slice in a Lune tool (S4).
export type Codec<T> = { encode: (value: T) -> unknown, decode: (stored: unknown) -> T }

-- An entry of a codec list (S4, design 30.2). Each entry encodes and decodes the shape of its own
-- version, and `Codec<T>` is invariant in T, so neither `Codec<unknown>` nor a union holds them
-- all. The old solver also takes the type of the first entry for an inline list of different
-- shapes (requirements, section 0): each entry is annotated `AnyCodec` where it is written.
export type AnyCodec = Codec<any> -- any: a Luau list cannot give each of its entries its own type

-- A slice that left the game (S6, design 30.2): no default and no handle. It keeps its codecs and
-- its steps, which bring its stored value to where the moves that read it take it, the label
-- `"retired"`, after its last step. The save that stores their result removes its data and
-- stores its migration version one above its list, so an older build that still declares the
-- slice refuses the record (S3).
export type RetiredSliceDefinition = {
    key: string,
    codec: (AnyCodec | { AnyCodec })?,
    migrations: { Migration }?,
    -- The kind of record that held the slice (N7), as its live declaration had it: its moves read
    -- it in records of that kind only. Absent: profiles and world records.
    kind: NamingTypes.RecordKind?,
}

-- The newest pair of versions of each slice of a build, by key (design 30.5): the length of its
-- codec list and of its migration list. A retired slice has none: it is never written.
export type Schema = { [string]: { codec: number, version: number } }

export type SliceDefinition<T> = {
    key: string,
    default: T,
    -- What a new profile starts with in Studio, instead of `default`.
    studio: T?,
    -- Inferred from `default` when absent.
    validate: ((value: unknown) -> boolean)?,
    -- Append only: the position of a step is its version (S2).
    migrations: { Migration }?,
    -- One codec (version 1), or the list of every codec this slice was ever written with, oldest
    -- first: saves write with the last, a load decodes with the one that wrote the stored form (S4).
    -- Append only.
    codec: (Codec<T> | { AnyCodec })?,
    -- The largest encoded size of the slice, in bytes (E7).
    maxBytes: number?,
    -- Refuses a buffer in the stored value of the slice. Off by default: a data store keeps the
    -- bytes of a buffer, but a tool that reads the stored JSON then sees base64.
    refuseBuffers: boolean?,
    -- The options of the instance this slice sets for itself (`ControlFormat`): the freeze of its
    -- values (production only), its writing mode, the double run, the replay check and the check
    -- of its stored form at every write (A10, A11, I6).
    freezeValues: boolean?,
    writes: ControlTypes.Writes?,
    doubleRun: boolean?,
    replayCheck: boolean?,
    validateEveryWrite: boolean?,
    -- The kind of record that holds the slice (N7): "slot" or "member" for a kind the instance
    -- declares in `kinds`. Absent: the slice is held by profiles and world records, as before.
    kind: NamingTypes.RecordKind?,
}

-- What an operation is declared with, on the handle of its slice (`slice.operation`).
export type OperationDefinition<T, A, R> = {
    -- Unique in the game, "Feature.verb".
    name: string,
    -- Pure. Nil refuses, and the second result then says why. In the writing mode `copy` (the
    -- default) `data` is a private copy `run` may change in place and return; in `clone` it is the
    -- frozen value, cloned along the path `run` changes (A10).
    run: (data: T, args: A) -> (T?, R),
    -- The writing mode of this operation, over its slice's.
    writes: ControlTypes.Writes?,
    -- For analytics: "Gameplay", "Shop"...
    category: string?,
    -- An id that names one application of the operation. The core hands it to the listeners of
    -- `applied`; remembering it across saves is the work of the module that needs it (receipts,
    -- inbox), so the core alone refuses no duplicate.
    once: ((args: A) -> string)?,
}

-- The typed handle of a declared slice (requirement A16). Every call that takes a function of the
-- slice's data is a method of the handle, where T is already known: Luau then types the
-- parameters of that function with no annotation, under both solvers. Neither solver infers them
-- when T is a generic of the same call (design 9.4). `default` only carries the type: the
-- registry of the instance holds the declaration.
export type Slice<T> = {
    key: string,
    default: T,
    -- A quantity that is value: lowering it moves value (A3). Declared before the first load.
    -- A total summed over the items of a list is measured with `perItem`, which caches what each
    -- frozen item adds (A10). Refused by an `unlocked` instance, which holds no value (C3).
    total: (name: string, measure: (data: T) -> number) -> (),
    -- The ids of the unique items held (I1): dropping one is a move of value. Declared before the
    -- first load, once.
    uniques: (list: (data: T) -> { [string]: boolean }) -> (),
    operation: <A, R>(definition: OperationDefinition<T, A, R>) -> Operation<A, R>,
    -- `edit` returns the new value, or nil to change nothing. Never yields.
    update: (id: Id, edit: (data: T) -> T?) -> Result<T>,
    changed: (listener: (id: Id, new: T, old: T, operation: string?) -> ()) -> Cleanup,
    -- `playerData.allow` for this slice alone: `hook` is asked only about requests whose `slice`
    -- is this one, among every allow hook of the instance in the order they were added; the
    -- first reason refuses. What it returns removes the hook.
    allow: (hook: AllowHook) -> Cleanup,
    -- `collect` is called when a save takes its snapshot; what it returns replaces the slice.
    beforeSave: (collect: (id: Id, data: T) -> T?) -> Cleanup,
}

-- The typed handle of a declared operation. `sample` is never called: it only carries the types of
-- the arguments and of the result, and is required because the old solver infers no generic
-- through an optional function type (`carryTypes`).
export type Operation<A, R> = { name: string, slice: string, sample: (args: A) -> R }

-- One step of `applyAll`, all or nothing with the others (requirements A1, A19): a named
-- operation (`step`), or a plain update of one slice (`edit`), its edit with the type erased. The
-- two members have distinct shapes, so both solvers keep `kind` a literal; a game never writes the
-- tag. A transaction takes operation steps only: an edit function has no name another server
-- could run.
export type OperationStep = { kind: "operation", id: Id, operation: string, args: unknown }
export type UpdateStep = { kind: "update", id: Id, slice: string, edit: (data: unknown) -> unknown }
export type Step = OperationStep | UpdateStep

-- Where a change of a record comes from (requirement A14): the game's own call (`game`), the debit
-- of a transfer a module sends (`debit`), the credit of a transfer arriving (`credit`), the grant
-- of a purchase (`receipt`), an item given back to its owner (`restore`).
export type Origin = "game" | "debit" | "credit" | "receipt" | "restore"

-- What a game's `allow` hook is asked about (requirement A14): an operation or a plain update of
-- one record, before it runs. Never a credit nor a receipt grant: they complete a move another
-- record already made or a purchase already paid, so a refusal could only lose them or block them
-- for good, and the core applies them without asking.
export type Request = {
    id: Id,
    record: string,
    slice: string,
    -- The name of the operation; nil for a plain update.
    operation: string?,
    -- The arguments of the operation; nil for a plain update.
    args: unknown,
    -- The other record, when a module applies the operation for a transfer.
    counterpart: string?,
    -- `game`, `debit` or `restore`: the hook is never asked about the others.
    origin: Origin,
}

-- Accepts a request (nil) or refuses it with a reason: a rate limit ("Limited"), an anti-cheat
-- rule, a closed feature ("Closed"). Never yields. One that raises is reported and refuses nothing.
export type AllowHook = (request: Request) -> Reason?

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
    -- Players isolated by configuration (N4), by user id: another profile under the same id
    -- (`tester`), a fresh data version, or both. `{ [1234567890] = { tester = "fresh" } }`.
    testers: { [number]: NamingTypes.Override }?,
    -- States a reset of the data in production (N5): the data version whose new store names the
    -- manifest may list while it already lists others. Without it, the start fails there.
    acknowledgedReset: number?,
    -- The kinds of records beyond the profile and the world a game uses (N7, N8), with their
    -- bounds: `{ slot = { maxSlots = 5 }, member = { maxRecords = 50 } }`. Absent: none, and no
    -- index nor members zone exists. Every record of a kind renews at the period of the profile
    -- (`SessionFormat.RENEW_PERIOD_SECONDS`): the lease is not written in the record, so a
    -- longer period for one kind would need every server to agree on it.
    kinds: RecordsTypes.KindsConfig?,
    -- The options below are declared with their scopes and defaults in `ControlFormat` (C1, C2);
    -- an unknown name is refused. "Forced": always on in Studio and under the test world (C4).
    -- The rules of the records of this instance (C3): "session" by default, or "unlocked" for data
    -- with no value (settings), with no owner and no lease.
    mode: ControlTypes.Mode?,
    -- Where the records live (A18): "auto" by default, Roblox's data stores, and memory stores when
    -- one probing read in Studio says Studio has no access to them; "roblox", the data stores
    -- whatever Studio says (a load then fails as on an outage); "memory", memory stores, in Studio
    -- and tests only. Never memory on a live server.
    storage: ControlTypes.StorageOption?,
    -- A fresh read before every write that may commit (design 6.5). Off by default.
    freshReadBeforeWrite: boolean?,
    -- How new codec entries and migration steps reach the stored data (S3, design 30.5): "atOnce",
    -- the default and the only form built yet, writes every slice with its last codec entry and at
    -- its last migration version, and an older server refuses those records before the lock.
    rollout: ControlTypes.Rollout?,
    -- The share of the request budgets left to the game's own requests, from 0 to under 1 (E3).
    -- 0.5 by default. The library keeps its writes within the rest: when that is short, the
    -- periodic saves wait, up to twice their period, and `saveAsync` answers `Failed`.
    budgetReserve: number?,
    -- Deep-freezes every value handed out, so a change in place raises. On by default, in Studio
    -- and in production alike (docs/values.md measures the cost); false turns it off outside
    -- Studio and the test world, where it is forced; a slice may set its own.
    freezeValues: boolean?,
    -- Refuses with an error a plain update that lowers a declared total (A3). Off by default: the
    -- update is applied and counted; forced.
    strictUpdates: boolean?,
    -- The largest encoded size of a slice, in bytes, for the slices that set none (E7).
    maxBytes: number?,
    -- Refuses a buffer in the stored value of every slice that sets nothing itself.
    refuseBuffers: boolean?,
    -- Emits the `debug` events of every protocol step to `report.log` (X7). Off by default.
    debug: boolean?,
    -- What `run` and `edit` get (A10): "copy" by default, or "clone"; a slice or an operation may
    -- set its own. In Studio a copy-mode write over about 1 ms warns once per slice.
    writes: ControlTypes.Writes?,
    -- The development checks of A11, off by default in production and forced in Studio and tests:
    -- each operation and edit run twice and compared, and each save replaying what was applied.
    doubleRun: boolean?,
    replayCheck: boolean?,
    -- Game code the library calls runs in a coroutine made for the call, and a yield refuses the
    -- call with `Yielded` (A12). On by default; forced.
    detectYields: boolean?,
    -- Checks each new value of a slice whole on its stored form, with its depth and the path of
    -- what is wrong, not on its new tables only (I6, design 20.4), so a codec that writes a form a
    -- data store refuses is found at the edit that caused it. Off by default; forced; a slice may
    -- set its own.
    validateEveryWrite: boolean?,
    -- The views of this server (A17): how long one is answered from memory (30 seconds), how
    -- many records are kept (200), and how many reads they send in a minute at most (60).
    viewSeconds: number?,
    viewEntries: number?,
    viewReadsPerMinute: number?,
}

export type PlayerDataSignals = {
    loaded: Signal<Id>,
    saved: Signal<Id, SaveOutcome, number>,
    -- An `Unknown` save settled by what a later write read in the key (E1): `Saved` when that
    -- very revision was there, `Failed` when it can no longer land, and `Unknown` for good when
    -- a later revision replaced it before anyone could tell.
    saveResolved: Signal<Id, number, SaveOutcome>,
    -- The answer of `canMoveValue` changed (A9).
    canMoveValueChanged: Signal<Id, boolean>,
    sessionLost: Signal<Id>,
    -- "Saved", "Requested" (another server asked for the record), "NotOwned" or "Unknown".
    released: Signal<Id, string>,
    applied: Signal<Applied>,
}

-- A record read with no session (requirement A17, design 29.1): a copy, frozen, that grants
-- nothing. No update, no operation and no move of value may rest on it: it may be stale.
export type View = {
    -- False when the key holds nothing: `read` then answers nil, never a default.
    exists: boolean,
    -- Another server holds the record: what it last saved, at most a renewal period behind its
    -- memory. What waits in its inbox, its orders or a prepared transaction is not applied.
    held: boolean,
    -- The value of a slice this instance declares, decoded and migrated as a load would, frozen.
    read: <T>(slice: Slice<T>) -> T?,
}

export type PlayerData = {
    slice: <T>(definition: SliceDefinition<T>) -> Slice<T>,
    -- Declares a slice that left the game, which moves still read (S6). Before the first load.
    retiredSlice: (definition: RetiredSliceDefinition) -> (),
    -- The newest pair of versions of every slice this build declares (design 30.5).
    schema: () -> Schema,

    -- Nil when no session is held. Never yields.
    read: <T>(id: Id, slice: Slice<T>) -> T?,
    apply: <A, R>(id: Id, operation: Operation<A, R>, args: A) -> Result<R>,
    step: <A, R>(id: Id, operation: Operation<A, R>, args: A) -> Step,
    -- A plain update of one slice as a step of `applyAll` (A19): `edit` as in `Slice.update`.
    edit: <T>(id: Id, slice: Slice<T>, edit: (data: T) -> T?) -> Step,
    -- One record, all or nothing, synchronous. The results of the steps, in order: the result of
    -- an operation, the new value of an update.
    applyAll: (steps: { Step }) -> Result<{ unknown }>,
    -- Whether value may leave the record now (A9).
    canMoveValue: (id: Id) -> boolean,

    -- These three yield.
    saveAsync: (id: Id) -> SaveOutcome,
    loadAsync: (id: Id, cancelled: (() -> boolean)?, mode: LoadMode?) -> Result<Session>,
    releaseAsync: (session: Session) -> SaveOutcome,
    -- Reads a record without taking it (A17): one read of the key, never a write, kept
    -- `viewSeconds` for every caller of this server. Yields, unless this server holds the record,
    -- which is answered from memory, or the view is kept. `Limited` when the read budget is low:
    -- a view never delays a load. A load's refusals (`NewerData`, `Corrupt`, `Erased`, ...) and
    -- `ReadFailed`, which is not kept.
    viewAsync: (id: Id) -> Result<View>,
    -- Sends a player to another place or server (requirement E9). Yields. `send` is the game's
    -- call to `TeleportService`, made only once the record is saved and released, so the
    -- destination finds it free; nothing of value goes in `TeleportData`. When the teleport does
    -- not happen the reason is a `TeleportRefusal`, and the player keeps a session here: the same
    -- one, or the record loaded again (`loaded` fires, `sessionOf` gives the new session).
    -- `cancelled` says that the player left meanwhile: nothing is loaded again for a player who
    -- is gone. On `TeleportInitFailed` for a player this call sent, `bindPlayers` loads the record
    -- again; a game that binds its players itself calls `loadAsync` there.
    teleportAsync: (id: Id, send: () -> (), cancelled: (() -> boolean)?) -> Result<nil>,
    -- The session this server holds for an id, nil when it holds none.
    sessionOf: (id: Id) -> Session?,

    -- The records of a player beyond the profile (N7, N8): its save slots and what it has in each
    -- world, of the kinds the configuration declares. `createRecordAsync` lists the record in the
    -- index of the profile, held here, and in the members of its world, held here for a member
    -- record, before its first load writes it; it answers the session of the new record. A slot
    -- or member record that exists is loaded with `loadAsync` once the player chose it, and
    -- released with `releaseAsync`; the release of the profile releases them first. Both yield.
    createRecordAsync: (id: Id) -> Result<Session>,
    deleteRecordAsync: (id: Id) -> Result<nil>,
    -- No request: from the profile and the world record this server holds; empty otherwise.
    listRecords: (userId: number) -> { ListedRecord },
    listMembers: (worldId: string) -> { Member },
    -- Between a subject and the id the calls take (N7).
    idOf: (subject: Subject) -> Id,
    subjectOf: (id: Id) -> Subject?,

    -- `bind` is called for every session held and every session loaded later; what it returns is
    -- called when that session ends, for any reason.
    observe: (bind: (id: Id) -> Cleanup?) -> Cleanup,
    -- Asks `hook` before every operation and every plain update; the first reason refuses it and
    -- nothing changes. What it returns removes the hook. `signals.applied` is the hook after.
    allow: (hook: AllowHook) -> Cleanup,
    -- Switches the `debug` events of every protocol step on or off on this server, live (X7): from
    -- a switch, ConfigService or an admin command. Starts as the option `debug`.
    setDebug: (on: boolean) -> (),
    signals: PlayerDataSignals,
    -- Where the record of an id lives (N1): the only way from an id to a store and a key.
    nameOf: (id: Id) -> NamingTypes.Name,
    -- Lists the store names of this instance in the manifest of the game, and says whether they
    -- changed (N5). Yields. `bindPlayers` calls it first and fails the start on `Refused`.
    checkManifestAsync: () -> NamingTypes.ManifestSeen,
    -- What a module is built on (design 11.1). A game that loads no module never reads it.
    host: Host,
    -- Where the records of this instance live (A18): "roblox" or "memory", chosen once when the
    -- instance was made, or "probing" while the one read of the probe in Studio has not answered.
    storage: () -> ServiceTypes.StorageState,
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
    reason: Reason?,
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
-- "decided": kept, and no plug-in is asked whether value may leave, a move a prepare decided
-- earlier and a write made durable. Decided steps are run for one registered plug-in and only on
-- slices that plug-in reserves itself (its `changeBlocked` answers a reason for each): anything
-- else is refused with "NotReserved", so nothing moves value past a closed switch by asking for
-- it. The lease of the core is asked either way.
export type StepsMode = "trial" | "decided"

-- What a run of named steps on one session answered.
export type Tried = {
    ok: boolean,
    -- When not ok: what a plug-in reserves a slice with ("Busy"), "PluginFailed" when the
    -- `changeBlocked` of a plug-in threw, "NotReserved" for decided steps on a slice their plug-in
    -- does not reserve, "UnknownOperation" for a name this build does not declare, "Raised" when
    -- one threw (the detail is then the `Failure` with its stack), or any reason of an operation.
    reason: Reason?,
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
    -- True for a module that moves value: receipts, transfers, transactions, drops. Refused by an
    -- `unlocked` instance (C3).
    movesValue: boolean?,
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
    -- A reason to refuse moves of value, for the whole record (`slice` nil) or for one slice.
    moveBlocked: ((session: Session, slice: string?) -> Reason?)?,
    -- A reason to refuse every change of one slice, whether or not value leaves: a reservation.
    -- Asked by every update, every operation and every `beforeSave` collector. A release waits
    -- a few seconds for a reserved slice that has collectors, so a reservation must end by
    -- itself. One that throws or yields refuses the change with "PluginFailed".
    changeBlocked: ((session: Session, slice: string) -> Reason?)?,
    -- A reason to refuse what goes through a channel now: a closed switch, a rate limit.
    allow: ((session: Session, channel: string) -> Reason?)?,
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
    -- Whether the library may be loading this id again by itself, after a teleport that did not
    -- happen (E9): from the call to teleport until its reload answered. A `loaded` of the id
    -- announced meanwhile is that reload.
    reloading: (id: Id) -> boolean,
    canMoveValue: (session: Session) -> boolean,
    -- Calls `listener` when a session a plug-in may have met ends, however it ends.
    ended: (listener: (session: Session) -> ()) -> Cleanup,
    -- The zones of a session in memory. A zone starts as the record held it at the load, is a
    -- value that is never changed in place, and is replaced as a whole, so the snapshot of a
    -- save is free. They work while `isHeld` is true.
    zone: (session: Session, name: string) -> unknown,
    setZone: (session: Session, name: string, value: unknown) -> (),
    -- Runs a named operation on the memory of a session, as `apply` does, and says what moved.
    -- `counterpart` is the other record of the transfer, for the listeners of `applied`, and
    -- `origin` what the module does with it: the game's `allow` hooks are asked about a `debit` or
    -- a `restore`, never about a `credit` (A14).
    apply: (session: Session, operation: string, args: unknown, counterpart: string?, origin: Origin) -> Moved,
    -- Runs `run`, and counts every operation and update it applies, in this thread, as coming from
    -- `origin`: the receipts module grants a purchase through it, so whatever the game's grant
    -- calls is a `receipt`, which no `allow` hook refuses. `run` must not yield (A12): it runs in
    -- a coroutine of its own, closed if it yields. Answers how it failed, raised or yielded, with
    -- the stack (nil when it ran to its end), and whether it kept a change in the memory of a
    -- session (a slice or a zone) before it ended or failed. `settle` is then called with the
    -- same two answers, and no save of this instance takes its snapshot before it returned: what
    -- `settle` keeps (the purchase id of a grant) leaves in the same write as what `run` changed,
    -- even when `run` started a save (T5). `settle` must not yield.
    within: (
        origin: Origin,
        run: () -> (),
        settle: ((failure: LibraryTypes.Failure?, moved: boolean) -> ())?
    ) -> (LibraryTypes.Failure?, boolean),
    -- Runs named operations on the memory of a session, all or nothing. Never yields, never
    -- raises. The answer says whether the steps were accepted and which slices they touch. `by`
    -- is the plug-in the steps are run for, the very table it registered: "decided" needs it.
    -- The game's `allow` hooks are asked about trial steps, as about a `debit`, and never about
    -- decided ones, which complete what a prepare already accepted, as a `credit` does (A14).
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
    allow: (session: Session, channel: string) -> Reason?,
    -- True once the shutdown began.
    closing: () -> boolean,
    -- Emits the `debug` event of a step a module takes (a transfer, a transaction phase) about a
    -- session, while the game has `debug` on (X7). Costs nothing while it is off.
    log: (step: ServiceTypes.LogStep, session: Session?, fields: ServiceTypes.LogFields) -> (),
}

return nil
