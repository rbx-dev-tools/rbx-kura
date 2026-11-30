-- Types of the transfers module (design 11.3): gifts, messages and anything else that passes from
-- one record to another, delivered exactly once (requirements T1, T3, E2, I1).
--
-- The module is a plug-in of the core and knows it only through `Host`, the list of what it asks
-- of it. Until the core has its plug-in interface (design 11.1), `Host`, `Plugin`, `Result` and
-- `Pending` are declared here; they move to the core's own type files when those exist.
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

-- One transfer on its way: the stored shape of an entry of `outbox`, `inbox` and `parked`.
export type Delivery = {
    -- Source and target records, "<kind>/<key>".
    from: string,
    to: string,
    -- Per pair of source and target, counted from 1 by the source.
    seq: number,
    -- Name of the credit operation, and what it is given.
    operation: string,
    args: unknown,
    -- Total name -> amount the debit took, measured, never declared.
    amounts: { [string]: number },
    -- Ids of the unique items the debit took (I1), sorted. Absent when it took none.
    uniques: { string }?,
}

-- Any handle that carries the name of a declared operation: the core's `Operation<A, R>` does.
export type OperationRef = { name: string }

export type TransferDefinition = {
    -- Unique in the game, "Feature.verb".
    name: string,
    -- Lowers the source. An operation that moves nothing makes a message.
    debit: OperationRef,
    -- Raises the target by what the debit took.
    credit: OperationRef,
    -- The switch that closes this kind of transfer (X1). "gifts" when absent.
    channel: string?,
}

export type Transfer = { name: string, debit: string, credit: string, channel: string }

-- This server's hold on one record, as much of it as the module reads. The core's session has
-- both fields.
export type Session = {
    -- "<jobId>#<n>": never reused.
    sessionId: string,
    -- The record it holds, "<kind>/<key>".
    record: string,
}

-- What one operation did to the memory of a session: `OperationTypes.Outcome` of the core,
-- with the refusal as a reason.
export type Applied = {
    ok: boolean,
    -- When not ok: a reason of design 9.1 ("Frozen", "Refused", "Busy"...), "UnknownOperation"
    -- for a name this build does not declare, "Raised" when the operation threw.
    reason: string?,
    detail: unknown?,
    deltas: { [string]: number },
    uniquesIn: { string },
    uniquesOut: { string },
}

-- What a plug-in is told about the save its zones are merged into.
export type SaveContext = {
    -- The zones of the session as they were when the snapshot was taken, by name. A merge reads
    -- these and never the live memory, which may have moved since.
    memory: { [string]: unknown },
    releasing: boolean,
}

-- The plug-in interface of design 11.1, with what this module needs made explicit: the snapshot
-- given to `merge` and to `afterSave`.
export type Plugin = {
    name: string,
    -- The fields of `meta` it owns.
    zones: { string },
    -- Pure, never yields. Runs inside write 2: what the zone becomes in this write. Nil removes
    -- the zone from the record.
    merge: (zone: string, stored: unknown, memory: unknown, save: SaveContext) -> unknown,
    -- After a write 2 whose call ended, with the zones as its last transform saw them.
    afterSave: ((session: Session, outcome: SaveOutcome, seen: { [string]: unknown }, save: SaveContext) -> ())?,
    -- During a load, after write 1 and before `loaded`, with the zones the record held. May
    -- yield. False fails the load.
    resolveOnLoad: ((session: Session, seen: { [string]: unknown }) -> boolean)?,
    exitBlocked: ((session: Session, slice: string?) -> string?)?,
    beforeClose: (() -> ())?,
}

-- Where a record is stored.
export type Place = { store: string, key: string }

-- Everything the module asks of the core.
export type Host = {
    services: ServiceTypes.Services,
    -- Studio and tests: a credit that does not match its debit is a failure (`report.fail`), not
    -- only a count and a warning.
    strict: boolean,
    register: (plugin: Plugin) -> (),
    -- The record of an id, "<kind>/<key>".
    recordOf: (id: Id) -> string,
    -- Where a record is stored. Nil for a name this game cannot place.
    locate: (record: string) -> Place?,
    -- The session this server holds on a record, from `loaded` until a release is asked for.
    sessionOf: (record: string) -> Session?,
    -- Whether that very session is still held.
    isHeld: (session: Session) -> boolean,
    exitsOpen: (session: Session) -> boolean,
    -- Calls `listener` when a session ends, however it ends.
    ended: (listener: (session: Session) -> ()) -> LibraryTypes.Cleanup,
    -- The zones of a session in memory. A zone starts as the record held it at the load, is a
    -- value that is never changed in place, and is replaced as a whole. `zone`, `setZone` and
    -- `apply` work from `resolveOnLoad` on, and `isHeld` is true from there until the end.
    zone: (session: Session, name: string) -> unknown,
    setZone: (session: Session, name: string, value: unknown) -> (),
    -- Runs a named operation on the memory of a session, as `apply` does, and says what moved.
    -- `counterpart` is the other record of the transfer, for the audit.
    apply: (session: Session, operation: string, args: unknown, counterpart: string?) -> Applied,
    -- `saveAsync`: yields.
    save: (session: Session) -> SaveOutcome,
    -- A reason to refuse a transfer now: the switch of its channel, the sender's rate limit (E6).
    allow: ((session: Session, channel: string) -> string?)?,
}

export type Limits = {
    inboxMaxEntries: number,
    inboxMaxPerSender: number,
    outboxMaxEntries: number,
}

export type Config = {
    inboxMaxEntries: number?,
    inboxMaxPerSender: number?,
    outboxMaxEntries: number?,
}

-- What a deposit ended as. "Delivered": the entry is in the target's record, or was applied
-- there. "InboxFull": refused by a quota, to try again. "Erased": the target can never take
-- it. "Failed": the call failed or its answer could not be confirmed, to try again.
export type DepositOutcome = "Delivered" | "InboxFull" | "Erased" | "Failed"

-- What the deposit transform decided on one value.
export type DepositDecision = "Added" | "AlreadyApplied" | "AlreadyThere" | "InboxFull" | "Erased" | "Corrupt"

-- What a credit did: applied, parked for good, or refused for now.
export type CreditOutcome = "Applied" | "Parked" | "Later"

-- The deliveries of one held source record.
export type Source = {
    session: Session,
    -- Keys of the outbox entries a saved write of this session carried, or the load found.
    durable: { [string]: boolean },
    pendings: { [string]: PendingControl<nil> },
    -- Per target: failed tries in a row, and the local clock before which it is not tried again.
    attempts: { [string]: number },
    retryAt: { [string]: number },
    -- Targets that can never take an entry.
    blocked: { [string]: boolean },
    running: boolean,
    -- Opened to wake the loop before its delay.
    wake: LibraryTypes.Gate<boolean>?,
    -- Something moved while the loop was not waiting: it looks again before it sleeps.
    stirred: boolean,
    -- A save was asked for the entries a saved write has not carried yet.
    saving: boolean,
}

export type State = {
    host: Host,
    -- Where an error of a listener or of a resumed thread goes: `report.fail` of the services, the
    -- port for a defect of the game or of the library.
    raise: (message: string) -> (),
    limits: Limits,
    transfers: { [string]: Transfer },
    -- By session id: the sources with entries to deliver.
    sources: { [string]: Source },
    -- By session id: `applied` as the key holds it for a record this server holds, from its
    -- load or its last saved write. A credit given in memory is confirmed against it.
    savedApplied: { [string]: { [string]: number } },
}

export type Inbox = {
    transfer: (definition: TransferDefinition) -> Transfer,
    send: (fromId: Id, toId: Id, transfer: Transfer, args: unknown) -> Pending<nil>,
    -- Entries of a held record that could not be applied, by key. Empty when there are none.
    parked: (id: Id) -> { [string]: Delivery },
    -- Transfers of a held record not yet acknowledged, by key.
    outgoing: (id: Id) -> { [string]: Delivery },
}

return nil
