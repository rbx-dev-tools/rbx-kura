-- Types of the shared mode (requirement P6, design 34): a value one key holds that every server
-- writes through operations run inside the transform, applied once per writer and sequence number.
local LibraryTypes = require("../../libraries/LibraryTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")

type Id = PlayerDataTypes.Id
type Reason = PlayerDataTypes.Reason
type Pending<R> = PlayerDataTypes.Pending<R>
type PendingControl<R> = PlayerDataTypes.PendingControl<R>
type Result<R> = PlayerDataTypes.Result<R>
type Session = PlayerDataTypes.Session

-- What `createShared` is given. Every limit has a default (`SharedFormat`); an unknown field is
-- refused (C2).
export type Definition<T> = {
    -- Names the store of the kind: letters, digits, `_` and `-`.
    kind: string,
    -- What an absent key reads as, and the shape a stored value is filled from and checked against.
    default: T,
    -- The bound of the value, in bytes as the services count them (E7).
    maxBytes: number?,
    -- The bound of the log of writers a key keeps (34.4).
    maxWriters: number?,
    -- The least time between two writes of one key by one server.
    flushSeconds: number?,
    -- How long `readAsync` answers from what this server saw before it reads the key again.
    readSeconds: number?,
    -- Operations waiting per key on one server, beyond which `apply` answers `Limited`.
    maxPending: number?,
    -- Intents waiting per player record and kind, beyond which `applyFor` answers `Limited`.
    maxIntents: number?,
}

-- An operation of the shared value, declared on the handle (`shared.operation`), where T is known.
export type OperationDefinition<T, A, R> = {
    -- Unique in the kind, "Feature.verb".
    name: string,
    -- Pure, never yields, on a private copy it may change and return. Nil refuses, and the second
    -- result is the `detail` of the refusal: it is kept in the key, so it must be storable.
    run: (data: T, args: A) -> (T?, R),
}

-- The side of a shared operation on the player's record (`shared.withPlayer`, design 34.2):
-- operations of the player instance, run with the arguments of the shared one, for `applyFor`
-- only. `take` runs with the intent, in one change (a move of value out of the record); `give`
-- once the shared write applied; `giveBack` once it was refused. A call of its own, and not
-- fields of the definition: LuauSolverV2 types no parameter of `run` when the same table holds a
-- field read from a local (`take = game.spend`), measured with luau-lsp 1.69.0 (requirements,
-- section 0).
export type PlayerSide<A> = {
    -- any: an operation of the player instance whatever its result and its slice, which a field
    -- cannot name with a generic of its own.
    take: PlayerDataTypes.Operation<A, any>?,
    give: PlayerDataTypes.Operation<A, any>?, -- any: as `take`
    giveBack: PlayerDataTypes.Operation<A, any>?, -- any: as `take`
}

-- The typed handle of a shared operation. `sample` and `dataSample` are never called: they carry
-- the types, as those of `PlayerDataTypes.Operation`.
export type Operation<A, R, T> = {
    name: string,
    kind: string,
    sample: (args: A) -> R,
    dataSample: () -> T,
}

-- The handle `createShared` returns (design 34.2).
export type Shared<T> = {
    kind: string,
    default: T,
    operation: <A, R>(definition: OperationDefinition<T, A, R>) -> Operation<A, R, T>,
    -- Gives an operation its side on the player's record, once, before any record is loaded.
    withPlayer: <A, R>(operation: Operation<A, R, T>, player: PlayerSide<A>) -> (),
    -- What erasing one player from the value is (X5): pure, nil leaves the value as it is.
    forget: (fn: (data: T, userId: number) -> T?) -> (),
    -- The server path: at most once, lost when the server crashes before it is sent. Never yields.
    apply: <A, R>(sharedId: string, operation: Operation<A, R, T>, args: A) -> Pending<nil>,
    -- The player path: exactly once, through an intent in the player's record. Never yields.
    applyFor: <A, R>(id: Id, sharedId: string, operation: Operation<A, R, T>, args: A) -> Pending<nil>,
    -- The value this server last saw, frozen; nil when it never saw the key. Never yields.
    read: (sharedId: string) -> T?,
    -- The value, read again when this server saw it more than `readSeconds` ago. Yields then.
    readAsync: (sharedId: string) -> Result<T>,
    -- Runs `forget` for one player on one key, through the server path, and waits. Yields.
    forgetAsync: (sharedId: string, userId: number) -> Result<nil>,
    -- Empties the key for good: every later write is refused with `Erased`. Yields.
    eraseAsync: (sharedId: string) -> Result<nil>,
}

-- What a key holds (design 34.3).
export type WriterLog = {
    -- The highest sequence number of this writer the key applied.
    seq: number,
    -- The version of the key when this writer last wrote.
    at: number,
    -- The refusals of its last write, by sequence number as text.
    refused: { [string]: Refusal },
}

export type Refusal = { reason: Reason, detail: unknown }

export type Stored = {
    shared: number,
    version: number,
    data: unknown,
    writers: { [string]: WriterLog },
    -- The highest `at` of a writer the bound evicted.
    floor: number,
    erased: boolean?,
}

-- One operation as the transform is handed it.
export type Sent = {
    writer: string,
    seq: number,
    operation: string,
    args: unknown,
    -- The version of the key the server had seen when the operation was made.
    seen: number,
    -- It may have been sent before: by this server, or by the server that held the player's record.
    retry: boolean,
    -- The highest seq of this writer whose answer its owner keeps for good: the log may forget
    -- the refusals at or below it (design 34.4).
    ack: number,
}

-- What the key answered for one operation. Each member has its own shape, so both solvers keep
-- `kind` a literal.
export type Answer =
    { kind: "applied" }
    | { kind: "refused", refusal: Refusal }
    -- It may have landed before and its writer been evicted from the log since: not applied.
    | { kind: "unknown", floor: number }

-- What the transform needs of the kind, all pure.
export type Rules = {
    run: { [string]: (data: unknown, args: unknown) -> (unknown, unknown) },
    default: unknown,
    validate: (value: unknown) -> boolean,
    maxBytes: number,
    maxWriters: number,
    measure: (value: unknown) -> number,
}

-- An operation of the kind, as the module keeps it.
export type Declared = {
    name: string,
    run: (data: unknown, args: unknown) -> (unknown, unknown),
    take: string?,
    give: string?,
    giveBack: string?,
}

-- An intent of the player path, as the zone of the player's record keeps it.
export type Intent = { key: string, operation: string, args: unknown, seen: number }

export type Zone = { writer: string, next: number, intents: { [string]: Intent } }

-- One operation waiting on this server to be sent.
export type Waiting = {
    sent: Sent,
    -- The server path: the `Pending` the game holds.
    control: PendingControl<nil>?,
    -- The player path: the session whose record holds the intent.
    session: Session?,
}

export type Queue = {
    key: string,
    waiting: { Waiting },
    sending: boolean,
    -- The clock of the last send, and the failures in a row since the last confirmed one.
    lastSent: number?,
    failures: number,
    -- A send is planned.
    planned: boolean,
}

export type Seen = { data: unknown, version: number, at: number, erased: boolean }

export type State = {
    host: PlayerDataTypes.Host,
    kind: string,
    zone: string,
    store: string,
    keyOf: (sharedId: string) -> string,
    rules: Rules,
    declared: { [string]: Declared },
    forget: ((data: unknown, userId: number) -> unknown)?,
    limits: { flushSeconds: number, readSeconds: number, maxPending: number, maxIntents: number },
    -- The writer of the server path, and its next sequence number.
    writer: string,
    nextSeq: number,
    -- A writer id for a player record that has none yet (`newWriterId`).
    newWriter: () -> string,
    queues: { [string]: Queue },
    seen: { [string]: Seen },
    -- The read without the cache in flight per key, which every caller of `readAsync` waits on.
    reading: { [string]: LibraryTypes.Gate<Result<unknown>> },
    -- The intents of a session already queued or answered here, by session id and seq.
    queued: { [string]: { [string]: boolean } },
    -- Saves asked for, by session id.
    saving: { [string]: boolean },
    -- The `ack` of each writer this server sends for (design 34.4): the server path's, and each
    -- player record's by its writer, from the last snapshot of the record known to be saved.
    acks: { [string]: number },
    -- The answers of the server path settled so far, above its `ack`.
    settled: { [number]: boolean },
    closing: boolean,
    -- The `Pending` of each intent `applyFor` made here, by "<session id>#<seq>".
    controls: { [string]: PendingControl<nil> },
    -- Puts the intents of a session that are not queued yet back in the queues.
    requeue: (session: Session) -> (),
    -- The handles `operation` returned, by name: an operation of another kind is refused.
    handles: { [string]: unknown },
    raise: (message: string) -> (),
}

return nil
