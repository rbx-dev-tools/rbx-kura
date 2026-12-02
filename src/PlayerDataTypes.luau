-- The public types of the library (design 9.1): what a game names when it declares a slice or an
-- operation and when it reads a result.
local ConfigTypes = require("./ConfigTypes")
local ControlTypes = require("./core/control/ControlTypes")
local DeclarationTypes = require("./DeclarationTypes")
local LibraryTypes = require("./libraries/LibraryTypes")
local NamingTypes = require("./core/naming/NamingTypes")
local RecordsTypes = require("./core/records/RecordsTypes")
local ResultTypes = require("./ResultTypes")
local ServiceTypes = require("./core/services/ServiceTypes")
local ToolTypes = require("./core/tools/ToolTypes")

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
-- What an admin command reads of a player (X5, design 32.8): `exportAsync`.
export type PlayerExport = ToolTypes.PlayerExport
export type ExportedRecord = ToolTypes.ExportedRecord
export type ExportStatus = ToolTypes.ExportStatus
-- The versions of a record and what a restore is told (X2, design 32.8).
export type RecordVersion = ToolTypes.RecordVersion
export type RestoreOptions = ToolTypes.RestoreOptions
export type Cleanup = LibraryTypes.Cleanup
export type Signal<T...> = LibraryTypes.Signal<T...>

-- The answers of the library, defined in `ResultTypes.luau` and named from here: every reason a
-- call can fail with (A13), the one `Result`, what crosses a key (`Pending`), and what a save did.
export type Reason = ResultTypes.Reason
export type Result<R> = ResultTypes.Result<R>
export type ApplyResult<R, T> = ResultTypes.ApplyResult<R, T>
export type StepsResult = ResultTypes.StepsResult
export type StepRefusal = ResultTypes.StepRefusal
export type StepCause = ResultTypes.StepCause
export type Failure = ResultTypes.Failure
export type PendingStatus = ResultTypes.PendingStatus
export type Pending<R> = ResultTypes.Pending<R>
export type PendingControl<R> = ResultTypes.PendingControl<R>
export type TeleportRefusal = ResultTypes.TeleportRefusal
export type SaveOutcome = ResultTypes.SaveOutcome
-- The health of the data stores as this instance sees them (A32): "Degraded" from two failed,
-- throttled or unanswered calls in two minutes, or while the budget holds the saves back;
-- "Outage" from five that are at least half the calls (design 32.3).
export type Health = "Healthy" | "Degraded" | "Outage"
-- What `saveInfo` tells of the saves of a record this server holds (A32), frozen. `savedAt` is
-- the time (`os.time`, this server's clock) the last save of this session landed, `outcome` what
-- its last save answered, both nil before the first; `dirty` says a change waits for a save;
-- `bytes` is the size of the record its last confirmed save measured, nil before it.
export type SaveInfo = {
    savedAt: number?,
    outcome: SaveOutcome?,
    dirty: boolean,
    bytes: number?,
}

-- What a slice is declared with, defined in `DeclarationTypes.luau` (S2, S4, S6, design 30.2).
export type Migration = DeclarationTypes.Migration
export type Codec<T> = DeclarationTypes.Codec<T>
export type AnyCodec = DeclarationTypes.AnyCodec
export type RetiredSliceDefinition = DeclarationTypes.RetiredSliceDefinition
export type Schema = DeclarationTypes.Schema
export type SliceDefinition<T> = DeclarationTypes.SliceDefinition<T>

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
    -- The name of a marker the record keeps for good once the operation applied (A26): "Starter",
    -- "Code.SUMMER". An application whose marker the record holds, across servers and visits, is
    -- refused with "Duplicate", its `detail` the name. For what a record gets once, ever.
    marker: ((args: A) -> string)?,
}

-- An operation that takes no arguments (A25), on the handle of its slice (`slice.action`): its
-- handle is an `Operation<nil, R, T>`, so `apply(id, action)` needs no argument under either
-- solver, where an `operation` whose `run` ignores its arguments leaves their type unknown to the
-- old solver until a call fixes it.
export type ActionDefinition<T, R> = {
    name: string,
    -- Pure, as an operation's `run`; it is given no arguments.
    run: (data: T) -> (T?, R),
    writes: ControlTypes.Writes?,
    category: string?,
    once: (() -> string)?,
    marker: (() -> string)?,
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
    operation: <A, R>(definition: OperationDefinition<T, A, R>) -> Operation<A, R, T>,
    -- An operation with no arguments: `apply(id, action)` (A25).
    action: <R>(definition: ActionDefinition<T, R>) -> Operation<nil, R, T>,
    -- `edit` returns the new value, or nil to change nothing. Never yields.
    update: (id: Id, edit: (data: T) -> T?) -> Result<T>,
    -- Every change of the slice, once per write (A5): the new value, the old one, and the name
    -- and the arguments of the operation that made it, both nil for a plain update (A22). The
    -- arguments are the caller's own table: a listener reads them and never changes them.
    changed: (listener: (id: Id, new: T, old: T, operation: string?, args: unknown) -> ()) -> Cleanup,
    -- Calls `watch` with the value of the slice in every record held now, then with each new value
    -- (`changed`), and with its value in each record loaded later (A22). What it returns stops it.
    observe: (watch: (id: Id, value: T) -> ()) -> Cleanup,
    -- `playerData.allow` for this slice alone: `hook` is asked only about requests whose `slice`
    -- is this one, among every allow hook of the instance in the order they were added; the
    -- first reason refuses. What it returns removes the hook.
    allow: (hook: AllowHook) -> Cleanup,
    -- `collect` is called when a save takes its snapshot; what it returns replaces the slice.
    beforeSave: (collect: (id: Id, data: T) -> T?) -> Cleanup,
}

-- The typed handle of a declared operation. `sample` and `dataSample` are never called: they only
-- carry the types of the arguments, of the result and of the slice's data, and are required
-- because the old solver infers no generic through an optional function type (`carryTypes`).
-- T is the data of the slice, which `apply` answers (A22). Its default is `any` for the code that
-- names an operation by its arguments and result alone, `Operation<A, R>`: Luau has no read-only
-- field outside the `read` modifier the old solver lacks, so with any other default an
-- `Operation<A, R, Coins>` would not be an `Operation<A, R>` under LuauSolverV2.
export type Operation<A, R, T = any> = {
    name: string,
    slice: string,
    sample: (args: A) -> R,
    dataSample: () -> T,
}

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
-- Where the record of an id stands on this server (A29, design 32.1): "None" when this server has
-- no session on it (never loaded, released, or a load that stopped), "Loading" until `loaded`,
-- "Held", "Teleporting" from a teleport's last write until it is settled, "Releasing".
export type RecordState = "None" | "Loading" | "Held" | "Teleporting" | "Releasing"
-- What a load waits for (A29): "Reading" the key, "Waiting" for another server that holds the
-- record (asked to release it, or watched until its lease runs out), "Resolving" once the record
-- is taken, while the plug-ins resolve it before `loaded`.
export type LoadPhase = "Reading" | "Waiting" | "Resolving"
-- Why a session ends on this server (A30, design 32.1), told by `released` and by the last call
-- of the `beforeSave` hooks: "Left", the player left (`bindPlayers`, or a game's
-- `releaseAsync(session, "Left")`); "Released", the game released it; "Shutdown"; "Teleported",
-- the write of a teleport released it; "Requested", another server asked for it; "Replaced", a
-- newer load of the same record on this server; "Erased", by `eraseAsync` or the deletion of a
-- record; "LoadStopped", a load that took the record and gave it back before `loaded`.
export type EndReason =
    "Left"
    | "Released"
    | "Shutdown"
    | "Teleported"
    | "Requested"
    | "Replaced"
    | "Erased"
    | "LoadStopped"
-- What a game may give `releaseAsync` as its reason (A30): the rest are the library's own.
export type GameReleaseReason = "Left" | "Released"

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
    -- The arguments the operation was given, and the value of its slice it left, frozen (A22).
    args: unknown,
    data: unknown,
}

export type Config = ConfigTypes.Config

-- The copy of a record a load refused as `Corrupt` (I4, design 32.4), as `readQuarantineAsync`
-- reads it from its quarantine key. `raw` is the stored value as the data store gave it, before
-- any decoding; `version` and `updatedTime` are those of the key when it was copied.
export type QuarantineCopy = {
    -- Where the record lives (N1).
    store: string,
    key: string,
    raw: unknown,
    detail: string,
    version: string?,
    updatedTime: number?,
    -- When it was copied (seconds, `os.time`), and by which server.
    at: number,
    server: string,
}

export type PlayerDataSignals = {
    -- With whether this is the first player session of the record (`isNew`) and its count of
    -- sessions, this one included (A31).
    loaded: Signal<Id, boolean, number>,
    saved: Signal<Id, SaveOutcome, number>,
    -- An `Unknown` save settled by what a later write read in the key (E1): `Saved` when that
    -- very revision was there, `Failed` when it can no longer land, and `Unknown` for good when
    -- a later revision replaced it before anyone could tell.
    saveResolved: Signal<Id, number, SaveOutcome>,
    -- The answer of `canMoveValue` changed (A9).
    canMoveValueChanged: Signal<Id, boolean>,
    sessionLost: Signal<Id>,
    -- "Saved", "Requested" (another server asked for the record), "NotOwned" or "Unknown".
    -- Then why the session ended (A30): how the release's write ended does not change it.
    released: Signal<Id, string, EndReason>,
    -- The server began to shut down (E4, design 32.1): fired once, before any plug-in is told and
    -- any record released, so the game stops starting work that a call would refuse with `Closing`.
    closing: Signal<()>,
    applied: Signal<Applied>,
    -- The answer of `health()` changed (A32), with the new one.
    healthChanged: Signal<Health>,
    -- A load refused as `Corrupt` (I4), with what is wrong: once per refused load, after the raw
    -- value went to quarantine (`readQuarantineAsync`). For the game's monitoring.
    corrupt: Signal<Id, string>,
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
    -- What the key says of the record (A31): its count of sessions, its times, the numbers of each
    -- slice as stored, the key info, and its holder when another server holds it. Nil when the
    -- key holds nothing; answered from the session for a record held here.
    info: RecordInfo?,
}

-- The holder of a record another server holds, as a view reads it in the key (A31): the job id of
-- its server, from its session id; its place; and when it took the record, read on that server's
-- own clock. `place` and `since` are nil when the holder took it with a build older than A31.
export type RecordHolder = {
    server: string?,
    place: number?,
    since: number?,
}

-- What a game can know about a record (A31, design 32.2), read only. Times are seconds on the clock of
-- the data store service, never a server's: dates to show, not to measure a duration with.
export type RecordInfo = {
    -- The session held here is the first player session of the record: the load that created it,
    -- or the first after a tool or a module made it. False in a view, unless answered from the
    -- session held here.
    isNew: boolean,
    -- The player sessions the record had, this one included. A tool's quiet load does not count;
    -- a record from before the count started from its number of acquisitions.
    sessions: number,
    -- When the key was created, and its last write this server saw. Nil when no key info came.
    created: number?,
    updated: number?,
    -- The record format, and the migration version and the codec version of each slice this build
    -- declares (S2, S4): in a session, the numbers its data is at and every save writes.
    format: number,
    versions: { [string]: number },
    codecs: { [string]: number },
    -- The user ids and the metadata of the key info, as the last write carried them (N6).
    userIds: { number },
    metadata: { [string]: unknown },
    -- Who holds the record, in a view of a record another server holds; nil otherwise. Read only:
    -- nothing takes a record from its holder but the load protocol (P3).
    holder: RecordHolder?,
}

-- The calls of an instance bound to one player's profile (A24), from `forPlayer(player)`: each is
-- the instance's call with `player.UserId` as its id. `applyAll` refuses a step built for another
-- id with `SeveralRecords`.
export type PlayerHandle = {
    userId: number,
    read: <T>(slice: Slice<T>) -> T?,
    apply: <A, R, T>(operation: Operation<A, R, T>, args: A) -> ApplyResult<R, T>,
    step: <A, R>(operation: Operation<A, R>, args: A) -> Step,
    edit: <T>(slice: Slice<T>, edit: (data: T) -> T?) -> Step,
    applyAll: (steps: { Step }) -> StepsResult,
    waitForLoad: (maxSeconds: number?) -> Result<Session>,
}

export type PlayerData = {
    slice: <T>(definition: SliceDefinition<T>) -> Slice<T>,
    -- Declares a slice that left the game, which moves still read (S6). Before the first load.
    retiredSlice: (definition: RetiredSliceDefinition) -> (),
    -- The newest pair of versions of every slice this build declares (design 30.5).
    schema: () -> Schema,

    -- Nil when no session is held. Never yields.
    read: <T>(id: Id, slice: Slice<T>) -> T?,
    -- The result of the operation and, when it applied, the value of its slice it left (A22).
    apply: <A, R, T>(id: Id, operation: Operation<A, R, T>, args: A) -> ApplyResult<R, T>,
    step: <A, R>(id: Id, operation: Operation<A, R>, args: A) -> Step,
    -- A plain update of one slice as a step of `applyAll` (A19): `edit` as in `Slice.update`.
    edit: <T>(id: Id, slice: Slice<T>, edit: (data: T) -> T?) -> Step,
    -- One record, all or nothing, synchronous. The results of the steps, in order: the result of
    -- an operation, the new value of an update; and the value each step's slice was left with.
    applyAll: (steps: { Step }) -> StepsResult,
    -- The calls above bound to the profile of one player (A24): `forPlayer(player).read(coins)`.
    -- `player` is a Player, or any table with a numeric `UserId`; it is `unknown` because the old
    -- solver never takes a Player for a table type (requirements, section 0), and is checked when
    -- called.
    forPlayer: (player: unknown) -> PlayerHandle,
    -- Whether value may leave the record now (A9).
    canMoveValue: (id: Id) -> boolean,
    -- True once the server began to shut down, for good (E4): loads, teleports and moves of value
    -- are refused with `Closing` from then. `signals.closing` tells the moment.
    closing: () -> boolean,

    -- These three yield.
    saveAsync: (id: Id) -> SaveOutcome,
    loadAsync: (id: Id, cancelled: (() -> boolean)?, mode: LoadMode?) -> Result<Session>,
    -- `reason` says why, for `released` and the `beforeSave` hooks (A30): "Released" when omitted,
    -- "Left" for a player who left (as `bindPlayers` does).
    releaseAsync: (session: Session, reason: GameReleaseReason?) -> SaveOutcome,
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
    -- Yields until this server holds the record of an id, and answers its session (A23), or why
    -- not: the reason its load was refused with, `Left` (its loader gave it up because the player
    -- left, as `bindPlayers` does), `Timeout` once `maxSeconds` passed, `Closing`. Never polls.
    -- Without a time limit, it waits until a load of the id answers.
    waitForLoad: (id: Id, maxSeconds: number?) -> Result<Session>,
    -- The session this server holds for an id, nil when it holds none.
    sessionOf: (id: Id) -> Session?,
    -- Where the record of an id stands on this server (A29), and while it is "Loading", what the
    -- load waits for (nil otherwise). Never yields, sends nothing.
    state: (id: Id) -> (RecordState, LoadPhase?),
    -- What this server knows of the record it holds for an id (A31), frozen; nil when it holds none.
    -- Never yields.
    info: (id: Id) -> RecordInfo?,

    -- The records of a player beyond the profile (N7, N8): its save slots and what it has in each
    -- world, of the kinds the configuration declares. `createRecordAsync` lists the record in the
    -- index of the profile, held here, and in the members of its world, held here for a member
    -- record, before its first load writes it; it answers the session of the new record. A slot
    -- or member record that exists is loaded with `loadAsync` once the player chose it, and
    -- released with `releaseAsync`; the release of the profile releases them first. Both yield.
    createRecordAsync: (id: Id) -> Result<Session>,
    deleteRecordAsync: (id: Id) -> Result<nil>,
    -- For an admin, a test or the right to erasure (A28, X5). Both yield. `resetAsync` sets every
    -- slice of one record back to what a new record starts with, through its session when this
    -- server holds it, else by a quiet load and a release; "Held" while another server holds it.
    -- The zones stay (purchase ids, markers, transfers). Answers the outcome of the save.
    -- `eraseAsync` releases the record here, writes the erasure mark and removes the key; "Held"
    -- while another server holds it, "Busy" while value is on its way. One record: a player's
    -- slots and member records are erased before the profile.
    resetAsync: (id: Id) -> Result<SaveOutcome>,
    eraseAsync: (id: Id) -> Result<nil>,
    -- The quarantine of a record a load refused as `Corrupt` (I4). `readQuarantineAsync` reads its
    -- copy, nil when there is none. `repairCorruptAsync` writes a fixed record in place of the corrupt
    -- one, in one conditional write, only while the key still holds a value refused as `Corrupt`
    -- and only when `record` loads; it then removes the copy. `eraseAsync` removes the copy too.
    readQuarantineAsync: (id: Id) -> Result<QuarantineCopy?>,
    repairCorruptAsync: (id: Id, record: unknown) -> Result<nil>,
    -- Every record of a player, read only, for a data-access request (X5): the profile, then the
    -- slots and member records it lists, each with its slices in their stored form (plain tables,
    -- what JSON holds). Yields, unless every record is held here.
    exportAsync: (userId: number) -> Result<PlayerExport>,
    -- The versions a record's key keeps, oldest first, one per UTC hour, between two times in
    -- milliseconds since the Unix epoch (X2). Read only. Yields.
    listVersionsAsync: (id: Id, fromMs: number?, toMs: number?) -> Result<{ RecordVersion }>,
    -- Restores one record to the version current at `atMs`, through a quiet load, the codecs and
    -- migrations of a load, and a release: "Held" while any server holds it, "Busy" while value is
    -- on its way, "Erased" for an erased version or, unless `notErased`, a key that holds nothing.
    -- The zones of now stay. Answers the outcome of the save. Yields.
    restoreAsync: (id: Id, atMs: number, options: RestoreOptions?) -> Result<SaveOutcome>,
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
    -- Calls `hook(id, last)` before each save of a record this server holds, while its session is
    -- held (A27): what it changes goes through `apply`, `update` or `applyAll` and fires `changed`,
    -- and that save carries it. `last` is true for the save that ends the session here (a release,
    -- a teleport, the shutdown). Never yields. What it returns removes the hook. With `last`, the
    -- hook also gets why the session ends (A30), the reason `released` will give; nil otherwise.
    beforeSave: (hook: (id: Id, last: boolean, reason: EndReason?) -> ()) -> Cleanup,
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
    -- The health of the data stores as this instance sees them (A32), judged now. Never yields.
    health: () -> Health,
    -- The saves of a record this server holds (A32): when the last landed, what the last answered,
    -- whether a change waits, the stored size. Nil when no session is held. Never yields.
    saveInfo: (id: Id) -> SaveInfo?,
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
    -- Seals the declarations of the slices now, as the first load would (A15, design 31.13): a
    -- slice declared later raises, naming `what` and the game's line that called. `bindPlayers`
    -- calls it first, so a slice declared after it fails whether or not a player came yet.
    sealDeclarations: (what: string) -> (),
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
