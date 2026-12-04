-- What a module asks of the core and what the core asks of a module (design 11.1): the plug-in, the
-- host and what they exchange. `KuraTypes.luau` names each of them.
local LibraryTypes = require("./libraries/LibraryTypes")
local NamingTypes = require("./core/naming/NamingTypes")
local ProblemTypes = require("./ProblemTypes")
local RecordInfoTypes = require("./RecordInfoTypes")
local ResultTypes = require("./ResultTypes")
local ServiceTypes = require("./core/services/ServiceTypes")

type Id = RecordInfoTypes.Id
type Session = RecordInfoTypes.Session
type Reason = ResultTypes.Reason
type BlockReason = ResultTypes.BlockReason
type Result<R> = ResultTypes.Result<R>
type SaveOutcome = ResultTypes.SaveOutcome
type Failure = ResultTypes.Failure
type Cleanup = LibraryTypes.Cleanup

-- Where a change of a record comes from (requirement A14): the game's own call (`game`), the debit
-- of a transfer a module sends (`debit`), the credit of a transfer arriving (`credit`), the grant
-- of a purchase (`receipt`), an item given back to its owner (`restore`), a support order applied
-- by the owner of its record (`order`, design 33.1).
export type Origin = "game" | "debit" | "credit" | "receipt" | "restore" | "order"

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
    -- Valuable name -> the unique ids that came in, and that went out, sorted (design 35.7).
    uniquesIn: { [string]: { string } },
    uniquesOut: { [string]: { string } },
    -- The amounts of the slice after the operation, by valuable name.
    balances: { [string]: number },
}

-- One operation by its name, bound to a record: what a module stores of a step.
export type NamedStep = { operation: string, args: unknown }

-- What `host.steps` does with accepted steps. "trial": nothing is kept, nobody is told.
-- "decided": kept, and no plug-in is asked whether value may leave, a move a prepare decided
-- earlier and a write made durable. Decided steps are run for one registered plug-in and only on
-- slices that plug-in reserves itself (its `changeBlocked` answers a reason for each): anything
-- else is refused with "NotReserved", so nothing moves value past a block of moves by asking for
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
    moveBlocked: ((session: Session, slice: string?) -> BlockReason?)?,
    -- A reason to refuse every change of one slice, whether or not value leaves: a reservation.
    -- Asked by every update, every operation and every `beforeSave` collector. A release waits
    -- a few seconds for a reserved slice that has collectors, so a reservation must end by
    -- itself. One that throws or yields refuses the change with "PluginFailed".
    changeBlocked: ((session: Session, slice: string) -> BlockReason?)?,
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
    -- Why `id` cannot name the record a call gives value to or writes into (another player, a
    -- record of the world), in words, or nil: what a module asks before `recordOf` of an id the
    -- game may have taken from a client, which `recordOf` raises on.
    checkTarget: (id: unknown) -> string?,
    locate: (record: string) -> NamingTypes.Name?,
    -- The store and key of a kind of data that is not a record of this instance (the shared mode,
    -- design 34.3), in the stores of this server's context: `buildName` with that store kind.
    nameStore: (storeKind: string, subject: NamingTypes.Subject?) -> NamingTypes.Name,
    -- The data store a module keeps keys of its own in, outside every record (N3): `chosen`, the
    -- name the game gave it in the module's configuration, used as is, or `<storeName>.<kind>`.
    -- Raises on a kind or a name that is not a part of a name, on a name over 50 characters, and
    -- on a chosen name another store of the instance already has. Reached through
    -- `services.dataStores`, it follows the storage the instance chose (A18).
    storeName: (kind: string, chosen: string?) -> string,
    -- The store name the game gave this instance (`storeName`), used as is: what tells the
    -- instances of one server apart (a module over several of them, design 36.4).
    instanceName: string,
    -- Whether this instance declares the operation of that name: operations are declared per
    -- instance, so this is how a module over several instances routes a step (design 36.3).
    declares: (operation: string) -> boolean,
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
    saveAsync: (session: Session) -> SaveOutcome,
    -- Asks the game's `allow` hooks about a module's gesture that applies no operation now, as
    -- about the `debit` of `operation` with no arguments: the first reason, or nil. A module whose
    -- gesture applies an operation asks nothing: `apply` and `steps` ask the hooks themselves.
    allow: (session: Session, operation: string, counterpart: string) -> Reason?,
    -- True once the shutdown began.
    closing: () -> boolean,
    -- Emits the `debug` event of a step a module takes (a transfer, a transaction phase) about a
    -- session, while the game has `debug` on (X7). Costs nothing while it is off.
    log: (step: ServiceTypes.LogStep, session: Session?, fields: ServiceTypes.LogFields) -> (),
    -- Reports a problem the game must notice about the record of `id` (X8), as the core reports
    -- its own: one `[kura]` line, and `signals.problem` with the store and key of that record.
    -- `transaction` is the id of the trade, for a trade problem. A problem that concerns several
    -- records is reported once per record, each on the host of the instance that holds it.
    problem: (kind: ProblemTypes.ProblemKind, id: Id, detail: string, transaction: string?) -> (),
}

return nil
