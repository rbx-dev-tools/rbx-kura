-- The public types of the library (design 9.1): what a game names when it declares a slice or an
-- operation and when it reads a result.
local ConfigTypes = require("./ConfigTypes")
local ControlTypes = require("./core/control/ControlTypes")
local DeclarationTypes = require("./DeclarationTypes")
local HostTypes = require("./HostTypes")
local LibraryTypes = require("./libraries/LibraryTypes")
local NamingTypes = require("./core/naming/NamingTypes")
local RecordInfoTypes = require("./RecordInfoTypes")
local RecordsTypes = require("./core/records/RecordsTypes")
local ResultTypes = require("./ResultTypes")
local ServiceTypes = require("./core/services/ServiceTypes")
local ToolTypes = require("./core/tools/ToolTypes")

-- A user id, a world id, or the id of a slot or a member record (`idOf`, N7).
export type Id = RecordInfoTypes.Id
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
export type AllowReason = ResultTypes.AllowReason
export type BlockReason = ResultTypes.BlockReason
export type UpdateReason = ResultTypes.UpdateReason
export type ApplyReason = ResultTypes.ApplyReason
export type StepsReason = ResultTypes.StepsReason
export type AcquireReason = ResultTypes.AcquireReason
export type LoadReason = ResultTypes.LoadReason
export type WaitReason = ResultTypes.WaitReason
export type ViewReason = ResultTypes.ViewReason
export type CreateRecordReason = ResultTypes.CreateRecordReason
export type DeleteRecordReason = ResultTypes.DeleteRecordReason
export type ResetReason = ResultTypes.ResetReason
export type EraseReason = ResultTypes.EraseReason
export type QuarantineReason = ResultTypes.QuarantineReason
export type RepairReason = ResultTypes.RepairReason
export type ExportReason = ResultTypes.ExportReason
export type VersionsReason = ResultTypes.VersionsReason
export type RestoreReason = ResultTypes.RestoreReason
export type Result<R> = ResultTypes.Result<R>
export type ResultOf<R, E> = ResultTypes.ResultOf<R, E>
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
-- What a game reads of a record and of its session on this server, defined in
-- `RecordInfoTypes.luau` (A29 to A32, I4, design 32).
export type Session = RecordInfoTypes.Session
export type RecordState = RecordInfoTypes.RecordState
export type LoadPhase = RecordInfoTypes.LoadPhase
export type EndReason = RecordInfoTypes.EndReason
export type GameReleaseReason = RecordInfoTypes.GameReleaseReason
export type Health = RecordInfoTypes.Health
export type SaveInfo = RecordInfoTypes.SaveInfo
export type QuarantineCopy = RecordInfoTypes.QuarantineCopy
export type RecordHolder = RecordInfoTypes.RecordHolder
export type RecordInfo = RecordInfoTypes.RecordInfo
-- What a slice is declared with, defined in `DeclarationTypes.luau` (S2, S4, S6, design 30.2).
export type Migration = DeclarationTypes.Migration
export type Serializer<T> = DeclarationTypes.Serializer<T>
export type AnySerializer = DeclarationTypes.AnySerializer
export type RetiredSliceDefinition = DeclarationTypes.RetiredSliceDefinition
export type Schema = DeclarationTypes.Schema
export type SliceDefinition<T> = DeclarationTypes.SliceDefinition<T>
export type Valuable<T> = DeclarationTypes.Valuable<T>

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
}

-- The typed handle of a declared slice (requirement A16). Every call that takes a function of the
-- slice's data is a method of the handle, where T is already known: Luau then types the
-- parameters of that function with no annotation, under both solvers. Neither solver infers them
-- when T is a generic of the same call (design 9.4); the valuables of a slice, in its definition,
-- are typed when the call names T, `slice<<T>>(...)` (design 35.7). `default` only carries the
-- type: the registry of the instance holds the declaration.
export type Slice<T> = {
    key: string,
    default: T,
    operation: <A, R>(definition: OperationDefinition<T, A, R>) -> Operation<A, R, T>,
    -- An operation with no arguments: `apply(id, action)` (A25).
    action: <R>(definition: ActionDefinition<T, R>) -> Operation<nil, R, T>,
    -- `edit` returns the new value, or nil to change nothing. Never yields.
    update: (id: Id, edit: (data: T) -> T?) -> ResultOf<T, UpdateReason>,
    -- Every change of the slice, once per write (A5): the new value, the old one, and the name
    -- and the arguments of the operation that made it, both nil for a plain update (A22). The
    -- arguments are the caller's own table: a listener reads them and never changes them.
    changed: (listener: (id: Id, new: T, old: T, operation: string?, args: unknown) -> ()) -> Cleanup,
    -- Calls `watch` with the value of the slice in every record held now, then with each new value
    -- (`changed`), and with its value in each record loaded later (A22). What it returns stops it.
    observe: (watch: (id: Id, value: T) -> ()) -> Cleanup,
    -- `store.allow` for this slice alone: `hook` is asked only about requests whose `slice`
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
    -- Where the change comes from: `game`, `debit`, `restore`, `credit`, `receipt` or `order`.
    origin: Origin,
    -- A credit, a receipt grant or a support order (design 33.1): it happens whatever the hook
    -- answers, and its answer is ignored. The hook is asked so the game's logs see it.
    mandatory: boolean,
}

-- Accepts a request (nil) or refuses it with a reason: a rate limit ("Limited"), an anti-cheat
-- rule, a closed feature ("Closed"). Never yields. One that raises is reported and refuses nothing.
export type AllowHook = (request: Request) -> AllowReason?

-- What an applied operation moved, measured from the valuables of its slice (A4, design 35.7).
export type Applied = {
    id: Id,
    operation: string,
    slice: string,
    -- Valuable name -> difference, for the amounts that moved (design 35.7).
    deltas: { [string]: number },
    -- Valuable name -> the unique ids that came in, and that went out, sorted (design 35.7).
    uniquesIn: { [string]: { string } },
    uniquesOut: { [string]: { string } },
    -- The record and the session the operation was applied in.
    record: string,
    session: string,
    -- The other record of a transfer or of a transaction, when a module applied the operation.
    counterpart: string?,
    -- Where the change came from (A14): "order" for a support order its owner applied (33.1).
    origin: Origin,
    -- The amounts of the slice after the operation, by valuable name.
    balances: { [string]: number },
    -- The arguments the operation was given, and the value of its slice it left, frozen (A22).
    args: unknown,
    data: unknown,
}

export type Config = ConfigTypes.Config

export type StoreSignals = {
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
    -- A load refused as `Corrupt` (I4), with what is wrong: once per refused load, after the copy
    -- of the raw value to quarantine was tried. Then whether the quarantine key holds that copy
    -- now (`readQuarantineAsync`): false when the copy failed (the next load tries again) or the
    -- key held nothing. For the game's monitoring.
    corrupt: Signal<Id, string, boolean>,
    -- A value a slice's `beforeSave` collector handed over was refused (A27): the slice, and the
    -- reason of the check that refused it, as `slice.update` would have been refused. The slice
    -- kept its value and the save went on.
    beforeSaveRefused: Signal<Id, string, Reason>,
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
    waitForLoadAsync: (maxSeconds: number?) -> ResultOf<Session, WaitReason>,
}

export type Store = {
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
    loadAsync: (id: Id, cancelled: (() -> boolean)?, mode: LoadMode?) -> ResultOf<Session, LoadReason>,
    -- `reason` says why, for `released` and the `beforeSave` hooks (A30): "Released" when omitted,
    -- "Left" for a player who left (as `bindPlayersAsync` does).
    releaseAsync: (session: Session, reason: GameReleaseReason?) -> SaveOutcome,
    -- Reads a record without taking it (A17): one read of the key, never a write, kept
    -- 30 seconds (`ViewFormat.SECONDS`) for every caller of this server. Yields, unless this server holds the record,
    -- which is answered from memory, or the view is kept. `Limited` when the read budget is low:
    -- a view never delays a load. A load's refusals (`NewerData`, `Corrupt`, `Erased`, ...) and
    -- `ReadFailed`, which is not kept.
    viewAsync: (id: Id) -> ResultOf<View, ViewReason>,
    -- Sends a player to another place or server (requirement E9). Yields. `send` is the game's
    -- call to `TeleportService`, made only once the record is saved and released, so the
    -- destination finds it free; nothing of value goes in `TeleportData`. When the teleport does
    -- not happen the reason is a `TeleportRefusal`, and the player keeps a session here: the same
    -- one, or the record loaded again (`loaded` fires, `sessionOf` gives the new session).
    -- `cancelled` says that the player left meanwhile: nothing is loaded again for a player who
    -- is gone. On `TeleportInitFailed` for a player this call sent, `bindPlayersAsync` loads the record
    -- again; a game that binds its players itself calls `loadAsync` there.
    teleportAsync: (id: Id, send: () -> (), cancelled: (() -> boolean)?) -> ResultOf<nil, TeleportRefusal>,
    -- Yields until this server holds the record of an id, and answers its session (A23), or why
    -- not: the reason its load was refused with, `Left` (its loader gave it up because the player
    -- left, as `bindPlayersAsync` does), `Timeout` once `maxSeconds` passed, `Closing`. Never polls.
    -- Without a time limit, it waits until a load of the id answers.
    waitForLoadAsync: (id: Id, maxSeconds: number?) -> ResultOf<Session, WaitReason>,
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
    createRecordAsync: (id: Id) -> ResultOf<Session, CreateRecordReason>,
    deleteRecordAsync: (id: Id) -> ResultOf<nil, DeleteRecordReason>,
    -- For an admin, a test or the right to erasure (A28, X5). Both yield. `resetAsync` sets every
    -- slice of one record back to what a new record starts with, through its session when this
    -- server holds it, else by a quiet load and a release; "Held" while another server holds it.
    -- The zones stay (purchase ids, transfers). Answers the outcome of the save.
    -- `eraseAsync` releases the record here, writes the erasure mark and removes the key; "Held"
    -- while another server holds it, "Busy" while value is on its way. One record: a player's
    -- slots and member records are erased before the profile.
    resetAsync: (id: Id) -> ResultOf<SaveOutcome, ResetReason>,
    eraseAsync: (id: Id) -> ResultOf<nil, EraseReason>,
    -- The quarantine of a record a load refused as `Corrupt` (I4). `readQuarantineAsync` reads its
    -- copy, nil when there is none. `repairCorruptAsync` writes a fixed record in place of the corrupt
    -- one, in one conditional write, only while the key still holds a value refused as `Corrupt`
    -- and only when `record` loads; it then removes the copy. `eraseAsync` removes the copy too.
    readQuarantineAsync: (id: Id) -> ResultOf<QuarantineCopy?, QuarantineReason>,
    repairCorruptAsync: (id: Id, record: unknown) -> ResultOf<nil, RepairReason>,
    -- Every record of a player, read only, for a data-access request (X5): the profile, then the
    -- slots and member records it lists, each with its slices in their stored form (plain tables,
    -- what JSON holds). Yields, unless every record is held here.
    exportAsync: (userId: number) -> ResultOf<PlayerExport, ExportReason>,
    -- The versions a record's key keeps, oldest first, one per UTC hour, between two times in
    -- milliseconds since the Unix epoch (X2). Read only. Yields.
    listVersionsAsync: (id: Id, fromMs: number?, toMs: number?) -> ResultOf<{ RecordVersion }, VersionsReason>,
    -- Restores one record to the version current at `atMs`, through a quiet load, the serializers and
    -- migrations of a load, and a release: "Held" while any server holds it, "Busy" while value is
    -- on its way, "Erased" for an erased version or, unless `notErased`, a key that holds nothing.
    -- The zones of now stay. Answers the outcome of the save. Yields.
    restoreAsync: (id: Id, atMs: number, options: RestoreOptions?) -> ResultOf<SaveOutcome, RestoreReason>,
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
    signals: StoreSignals,
    -- Where the record of an id lives (N1): the only way from an id to a store and a key.
    nameOf: (id: Id) -> NamingTypes.Name,
    -- What a module is built on (design 11.1). A game that loads no module never reads it.
    host: Host,
    -- Where the records of this instance live (A18): "roblox", "memory" or "readOnly", chosen once when the
    -- instance was made, or "probing" while the one read of the probe in Studio has not answered.
    storage: () -> ServiceTypes.StorageState,
    -- The health of the data stores as this instance sees them (A32), judged now. Never yields.
    health: () -> Health,
    -- The saves of a record this server holds (A32): when the last landed, what the last answered,
    -- whether a change waits, the stored size. Nil when no session is held. Never yields.
    saveInfo: (id: Id) -> SaveInfo?,
}

-- What a module asks of the core and the core of a module, defined in `HostTypes.luau` (design
-- 11.1).
export type Origin = HostTypes.Origin
export type LoadMode = HostTypes.LoadMode
export type Moved = HostTypes.Moved
export type NamedStep = HostTypes.NamedStep
export type StepsMode = HostTypes.StepsMode
export type Tried = HostTypes.Tried
export type SaveContext = HostTypes.SaveContext
export type Plugin = HostTypes.Plugin
export type Host = HostTypes.Host

return nil
