-- Types of the session protocol (design 7): this server's hold on one record, from an acquisition
-- to a release or a loss, and what the pieces of one instance share.
local BudgetTypes = require("../budget/BudgetTypes")
local ControlTypes = require("../control/ControlTypes")
local HealthTypes = require("../health/HealthTypes")
local KuraTypes = require("../../KuraTypes")
local LibraryTypes = require("../../libraries/LibraryTypes")
local NamingTypes = require("../naming/NamingTypes")
local OperationTypes = require("../operations/OperationTypes")
local RecordTypes = require("../record/RecordTypes")
local RecordsTypes = require("../records/RecordsTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SliceTypes = require("../slices/SliceTypes")

export type Id = KuraTypes.Id
export type SaveOutcome = KuraTypes.SaveOutcome

-- "Held" has two faces, value can move or cannot, and the difference is not a state: it is
-- what `canMoveValue` computes from the clocks at every call. A teleport (design 23.1) has two states of
-- its own, both read-only with value unable to move, as "Releasing" is: "Teleporting" while its one
-- write that saves and releases is asked for or in flight, and "Resolving" once that write
-- answered `Unknown`, until a later write tells whether the release landed.
export type State = "Loading" | "Held" | "Teleporting" | "Resolving" | "Releasing" | "Ended"

-- A holder as a taker observed it. Liveness is the counter, never a date.
-- `lease` is the one the holder wrote in the record, when it did (`owner.lease`).
export type Holder = { sessionId: string, epoch: number, renewCount: number, lease: number? }

-- What a taker has watched: a holder, and the local instant its observation returned.
export type Observation = { holder: Holder, since: LibraryTypes.Stamp }

-- What a save answers through its lane. A table, because one solver widens a bare outcome to a
-- string when it infers the type a lane carries.
export type Answer = { outcome: SaveOutcome }

-- What a lane carries: a save the game or a module asked for, the periodic save that renews the
-- lease (the same write, told apart in the log, X7), the one try of a teleport to save and
-- release, or the save that releases and is tried until it lands.
export type SaveKind = "save" | "renew" | "teleport" | "release"

-- When the next periodic save or retry is due: `after` seconds from `from`.
export type Due = { from: LibraryTypes.Stamp, after: number }

-- The durations of the protocol at the renewal period of an instance, in seconds (`sessionTimes`).
export type Times = {
    -- Between two periodic saves; the most a crash loses.
    renew: number,
    -- From a time read before a renewal is sent, while it is confirmed (P2); what a taker waits,
    -- plus its margin, when the record names no longer lease (P3).
    lease: number,
    -- The longest a periodic save waits for the request budget after the last one (E3).
    stretch: number,
    -- How long before an announced restart every record is saved a second time (E8).
    restartLead: number,
    -- The longest a release or a teleport waits for a slice a plug-in reserves (design 7.2).
    reservedWait: number,
    -- How long a load waits before it answers `Timeout`.
    loadTimeout: number,
}

export type Session = {
    id: Id,
    name: NamingTypes.Name,
    -- Where the session is kept in `Context.sessions`: "<store>/<key>".
    path: string,
    store: ServiceTypes.DataStore,
    -- Set for a player record: the first write gives the key its user id.
    userId: number?,
    -- "<jobId>#<n>": made before the first call of the load and never reused.
    sessionId: string,
    -- What the game and the plug-ins name this session by. One table for the whole session.
    handle: KuraTypes.Session,
    epoch: number,
    state: State,
    -- What the load waits for while the state is "Loading", and "Resolving" once the record is
    -- taken and until `loaded` (A29): what `store.state` answers.
    loadPhase: KuraTypes.LoadPhase,
    -- Every declared slice by its key, as the game reads it.
    data: { [string]: unknown },
    -- Each slice this session changed, by key, with the last revision sent when it changed: the
    -- `unlocked` mode writes these and no other (C3), until a save sent after the change is
    -- confirmed. A slice whose migration steps the load ran counts as a change before the first save.
    changed: { [string]: number },
    -- The migration version and the serializer version of each declared slice, as the load prepared
    -- them (design 30.3): what the saves write with each slice.
    versions: { [string]: number },
    serializers: { [string]: number },
    -- The pair each slice was stored at when the record was loaded (`Prepared.held`): with
    -- `rollout = "twoStep"`, what a save writes before it wrote anything while the switches cannot
    -- be read (`writePair`).
    held: { [string]: SliceTypes.Pair },
    -- The stored form of each slice, as the last confirmed write sent it, with the live value it
    -- came from and its pair of versions (E10): a renewal with nothing changed writes these again.
    forms: { [string]: SliceTypes.StoredForm },
    -- The last size measured of a value of each slice that is not a table (a string, a number),
    -- with that value: such a value has no entry in the sizes kept by table (`recordRefusal`).
    scalarSizes: { [string]: SliceTypes.ScalarSize },
    -- Keys a record migration of the load moved elsewhere, which the saves remove from the key.
    removed: { string }?,
    -- The zones of the plug-ins in memory, by name (design 11.1): as the record held them at the
    -- load, then as the plug-ins replace them. A zone is replaced as a whole, never changed in
    -- place, so a shallow copy of this table is the snapshot of a save.
    zones: { [string]: unknown },

    -- The last revision sent, and the last one seen saved.
    revision: number,
    savedRevision: number,
    -- Revisions whose outcome is still unknown (E1).
    unresolved: { number },
    -- Revisions of the saves that release, so one that landed and raised is recognised.
    releaseRevisions: { [number]: boolean },
    -- The outcome of the last save that told something about the lease.
    lastOutcome: SaveOutcome?,
    -- Read before the call was sent, kept only when that call was saved (P2).
    leaseStart: LibraryTypes.Stamp?,
    -- Saves that failed in a row.
    failures: number,
    due: Due,
    -- When the game asked for each of its last saves, on the local clock (E6).
    forcedSaves: { number },
    -- The size of the record as its last confirmed save measured it, and whether a record over
    -- the warning size was reported (E7).
    recordBytes: number?,
    sizeWarned: boolean,
    -- What `saveInfo` tells (A32): the time on `clocks.time` the last save of this session
    -- landed, and what its last save answered, whatever it was.
    savedAt: number?,
    lastSaveOutcome: SaveOutcome?,

    lane: LibraryTypes.Lane<SaveKind, Answer>?,
    -- Set once a release was asked for: the answer of the call that serves it.
    releaseGate: LibraryTypes.Gate<Answer>?,
    releaseStart: LibraryTypes.Stamp?,
    -- Why the session ends, which `released` will say (A30): set when its release is asked for.
    releaseReason: ReleaseReason,
    -- Whether a write of this session went out with the mark of a teleport (design 35.4): a release
    -- asked for meanwhile, which keeps the player here, then removes the mark (`dropHandoff`).
    handoffSent: boolean,
    -- The data was collected for the snapshot that releases: later tries send the same, and call
    -- no collector a second time.
    finalCollected: boolean,
    -- The slices that collection had to skip, because a plug-in reserved them: a later try of
    -- the release collects those, and only those, once they are free.
    uncollected: { string },
    -- A newer load of the same record, or its caller, gave this load up.
    superseded: boolean,
    -- What the session answered last to `canMoveValue`, as announced, and the timer of its change.
    canMoveValueAnnounced: boolean,
    cancelMoveTimer: (() -> ())?,
    -- The timer of the next periodic save or retry.
    cancelSaveTimer: (() -> ())?,
    -- Opens when the session ends, with how: "lost", "Saved", "Requested", "NotOwned",
    -- "Unknown", or the reason a load stopped.
    ended: LibraryTypes.Gate<string>,
    -- What the save after the end answers.
    endOutcome: SaveOutcome,
    -- What `observe` binders returned for this session.
    cleanups: { () -> () },
    -- The log of the replay check (design 20.2), when a slice of this instance has it on.
    replay: Replay?,
    -- The count of sessions of the record and whether this session is its first (A31), as write 1
    -- left them; and what the key info of the last write or read of the session said.
    sessions: number,
    isNew: boolean,
    -- Whether the load of this session cleared the record under `freshOnJoin` (A34).
    cleared: boolean,
    keyFacts: RecordTypes.KeyFacts?,
    -- A20 (design 29.5): whether the saves of this session are owner writes (a player's load, not
    -- a tool's quiet one); the service's stamp of its acquiring write (`loaded`) and of the last
    -- owner write before it (`ownerWrite`), in seconds, nil when the record cannot say.
    ownerWrites: boolean,
    loaded: number?,
    ownerWrite: number?,
}

-- One write the replay check logged (design 20.2): an operation with its frozen arguments, an
-- edit with its closure, or a value set whole (a `beforeSave` collector, whose purpose is to bring
-- state from outside). `after` is the value the write left in memory: the replay compares with it.
export type ReplayEntry =
    {
        kind: "operation",
        slice: string,
        name: string,
        run: OperationTypes.Run,
        writes: ControlTypes.Writes,
        args: unknown,
        after: unknown,
    }
    | { kind: "edit", slice: string, edit: (data: unknown) -> unknown, writes: ControlTypes.Writes, after: unknown }
    | { kind: "set", slice: string, after: unknown }

-- What a save took of the log when it left: how many entries it covers, and the slices as it sent
-- them. When it is saved, those entries go and the slices become the new base.
export type ReplayCut = { count: number, data: { [string]: unknown } }

-- The log of the replay check of one session: the slices as last saved, what was applied since,
-- in order, and whether the log passed its bound (the replay of the next save is then skipped).
export type Replay = {
    base: { [string]: unknown },
    entries: { ReplayEntry },
    overflowed: boolean,
    cut: ReplayCut?,
}

export type Collector = (id: Id, data: unknown) -> unknown
export type Listener = (id: Id, new: unknown, old: unknown, operation: string?, args: unknown) -> ()
-- A game's hook before each save of a record (A27): `last` is true for the save that ends the
-- session here.
export type SaveHook = (id: Id, last: boolean, reason: KuraTypes.EndReason?) -> ()

-- One caller of `waitForLoadAsync` (A23): its thread, parked until `answer` is set, and the cancel of
-- its time limit.
export type LoadWait = {
    thread: thread,
    answer: KuraTypes.Result<KuraTypes.Session>?,
    cancelTimer: (() -> ())?,
}

export type Binder = (id: Id) -> (() -> ())?

-- What the pieces of one instance share. Two instances share nothing.
export type Context = {
    services: ServiceTypes.Services,
    -- What this instance allows itself to write (E3).
    budget: BudgetTypes.Budget,
    naming: NamingTypes.Context,
    slices: SliceTypes.Registry,
    operations: OperationTypes.Registry,
    signals: KuraTypes.StoreSignals,
    -- Every session of this server that has not ended, by its path. Nothing is keyed by a Player.
    sessions: { [string]: Session },
    -- The sessions a game can read, by id: from `loaded` to the end.
    held: { [Id]: Session },
    -- The sessions that hold their record, by session id: from the acquisition to the end. This
    -- is what a plug-in reaches through a handle.
    acquired: { [string]: Session },
    -- The plug-ins, in the order they registered, and who listens to the end of a session.
    plugins: { KuraTypes.Plugin },
    endListeners: { (session: KuraTypes.Session) -> () },
    -- Counts the loads of this server, for the session ids.
    loads: number,
    -- Set by the shutdown and never cleared: loads and moves of value are refused (E4).
    closing: boolean,
    closeStart: LibraryTypes.Stamp?,
    -- Whether the average size of the records held was reported (E7): once per instance.
    averageWarned: boolean,
    -- Cancels the second save an announced restart armed (E8), while it waits for its time.
    cancelRestart: (() -> ())?,
    -- The restart time of the last announcement, so the same announcement repeated saves nothing
    -- again (E8).
    restartAt: number?,
    -- The durations that follow from the option `renewSeconds`.
    times: Times,
    -- The rules this instance keeps (C3), where it runs (C4), and every option in force (C1, C2).
    mode: ControlTypes.Mode,
    environment: ControlTypes.Environment,
    settings: ControlTypes.Settings,
    -- Whether the `debug` events of the protocol are emitted (X7): the option, then switched live.
    debug: boolean,
    transforms: Transforms,
    strictUpdates: boolean,
    -- Game code runs through the yield check (A12).
    detectYields: boolean,
    -- Whether a load refused as "MissingField" raised already, in Studio and tests (A2).
    missingFieldRaised: boolean,
    -- The slices whose slow copy Studio already warned of (design 19.2): once per slice.
    slowCopyWarned: { [string]: boolean },
    -- The slices whose plain update lowered a total in production, warned of once each (A3).
    loweredWarned: { [string]: boolean },
    -- The writes of each session in the current window of the Studio warning of A5, by session.
    writeRates: { [Session]: WriteRate },
    collectors: { [string]: { Collector } },
    -- The hooks of `store.beforeSave`, in the order they were added (A27).
    saveHooks: { SaveHook },
    listeners: { [string]: { Listener } },
    binders: { Binder },
    -- The game's `allow` hooks, in the order they were added (A14).
    allowHooks: { KuraTypes.AllowHook },
    -- The origin `host.within` gives the operations of a thread while it runs (A14), by thread.
    origins: { [thread]: KuraTypes.Origin },
    -- Whether a change was kept in the memory of a session while that thread of `host.within` ran:
    -- a grant that fails after it changed memory still keeps its receipt (design 11.2).
    moved: { [thread]: boolean },
    -- How many `host.within` run now, and the saves that wait for them to end before they take
    -- their snapshot (`awaitWithin`).
    withins: number,
    withinWaiters: { thread },
    -- The reloads after a teleport that may be on their way, by id (`markReload`).
    reloads: { [Id]: number },
    -- The callers of `waitForLoadAsync` still waiting, by id (A23).
    loadWaits: { [Id]: { LoadWait } },
    -- The cause of a data store error that no retry can get past, in Studio only (A18), nil for
    -- any other: `createNoAccessCheck`.
    noAccess: (message: string) -> string?,
    -- Where an error of a listener or of a resumed thread goes.
    raise: (message: string) -> (),
    -- The kinds of records the game declares (N7), nil when it declares none: the index and the
    -- members zones then do not exist. The ids of the records whose creation or deletion runs on
    -- this server now, which the completion of an index leaves alone (N8).
    kinds: RecordsTypes.Kinds?,
    recordsBusy: { [number | string]: boolean }?,
    -- The health of the data stores as this instance sees them (A32): every data store call is
    -- told to it (`tellCall`). Set once the signals exist.
    health: HealthTypes.Monitor?,
}

-- The writes a session kept since `start`, and whether Studio warned of their rate (A5).
export type WriteRate = { start: number, count: number, warned: boolean }

-- What a call that reads a key answers.
export type Read = { value: unknown, info: ServiceTypes.KeyInfo? }

-- How write 1 of a load under `freshOnJoin` clears the slices of the record it takes (design
-- 35.4): "handoff", a player's profile, cleared unless its release was a teleport's, and then
-- stamped with `visit`, the session id of this load; "visit", a slot or a member record,
-- cleared unless it started fresh in `visit`, the visit of the profile this server holds.
export type FreshRule = { by: "handoff" | "visit", visit: string }

export type AcquireInput = {
    -- Made before the first call and kept for every retry.
    sessionId: string,
    -- The lease of this instance, written with the owner when the record is taken.
    lease: number,
    -- The holder watched so far, and whether it stayed still long enough (design 7.5).
    observed: Holder?,
    due: boolean,
    -- Whether a holder that is not taken over is asked for its record. False for a quiet load:
    -- write 1 then never leaves a release request in the key.
    request: boolean,
    written: RecordTypes.Written,
    -- The place of this server and the time of the call, in the holder that write 1 names (A31).
    place: number,
    at: number,
    prepare: (record: RecordTypes.Record) -> SliceTypes.Prepared,
    -- Under `freshOnJoin`, how the record this load takes is cleared to the defaults of its
    -- slices (design 35.4); nil for no clearing: the option off, a quiet load, a world record.
    fresh: FreshRule?,
}

export type AcquireSeen = {
    outcome: "Acquired" | "Waiting" | "Refused",
    -- Why, when refused.
    reason: KuraTypes.Reason?,
    detail: string?,
    -- An earlier attempt had landed: the session starts with no lease (design 7.3).
    adopted: boolean,
    -- The holder to watch, when waiting.
    holder: Holder?,
    epoch: number,
    prepared: SliceTypes.Prepared?,
    -- The zones of the record this session now holds: what the memory of its plug-ins starts as.
    zones: { [string]: unknown }?,
    -- When acquired: the count of sessions of the record, this one included, and whether this is
    -- its first player session (A31).
    sessions: number?,
    isNew: boolean?,
    -- When acquired: whether this write 1 cleared the record under `freshOnJoin` (A34).
    cleared: boolean?,
    -- When a player's load acquired: the service's stamp of the last owner write before it, in
    -- seconds, when the fold can tell it (A20, design 29.5).
    ownerWrite: number?,
}

export type SaveInput = {
    sessionId: string,
    epoch: number,
    -- The lease of this instance, written with the owner at every write that keeps it.
    lease: number,
    -- One more than the last revision sent.
    revision: number,
    -- The declared slices, encoded, by key.
    -- The slices this session changed that no confirmed save carries yet: the only ones the
    -- `unlocked` mode writes. The session mode writes every declared slice.
    slices: { [string]: unknown },
    changed: { [string]: boolean },
    -- The migration version and the serializer version of each declared slice, written with each slice
    -- the save writes (design 30.1).
    versions: { [string]: number },
    serializers: { [string]: number },
    -- Whether a stored record holds a slice this build declares at a version above its lists: a
    -- newer build wrote it. The unlocked mode, which has no owner to keep an older build out,
    -- writes nothing then (S3).
    isNewerData: (meta: RecordTypes.Meta) -> boolean,
    -- Keys to remove from the key: slices a record migration of the load moved elsewhere (S6).
    removed: { string }?,
    -- Whether this save releases the record: saving and releasing are one write (P4).
    release: boolean,
    -- Whether this release is the write of a teleport: the released owner is marked `handoff`
    -- (design 35.4).
    handoff: boolean,
    -- The revisions of the releases this session sent, this one included.
    releaseRevisions: { [number]: boolean },
    -- The last revision this session saw saved.
    savedRevision: number,
    written: RecordTypes.Written,
    -- Whether this write is an owner write (A20, design 29.5): the save of a player's session,
    -- never of a tool's quiet one. Write 2 stamps it in `written.owner`.
    owner: boolean,
    -- What the zones become in this write, from the zones the key holds: the zones of the
    -- plug-ins merged with the snapshot of memory, every other zone as it was (design 11.1).
    -- Pure: the service may run it several times.
    mergeZones: (stored: { [string]: unknown }) -> { [string]: unknown },
}

export type SaveSeen = {
    outcome: "Saved" | "NotOwned",
    -- The key names this session as its owner.
    owned: boolean,
    -- The revision of this session the key holds, when its last write is of this session.
    stored: number?,
    -- A release this session sent is in the key.
    releaseLanded: boolean,
    -- A release request that targets this session is in the key.
    requested: boolean,
    -- A write this session saw saved is gone from the key.
    lost: boolean,
    -- The zones the key held, by name. None when the value was not a record.
    zones: { [string]: unknown },
}

-- What became of one write 2 (`sendSave`): what its last transform saw, whether it committed, the
-- outcome, and the limit a throttle code named when the call raised with one (E3).
export type Sent = {
    seen: SaveSeen?,
    committed: boolean,
    outcome: SaveOutcome,
    throttle: BudgetTypes.ThrottleLevel?,
}

-- Write 1 and write 2 of the mode of an instance (`modeTransforms`): pure functions of the stored
-- value, run by the service as many times as it needs.
export type Transforms = {
    acquire: (input: AcquireInput, value: unknown) -> (RecordTypes.Record?, AcquireSeen),
    save: (input: SaveInput, value: unknown) -> (RecordTypes.Record?, SaveSeen),
}

-- What became of the quarantine copy of a record a load refused as `Corrupt` (I4, design 32.4):
-- written now, kept from an earlier load, not written, or nothing to copy (the key held nothing).
export type QuarantineOutcome = "Written" | "Kept" | "Failed" | "Empty"

-- What one hook answered (`askHook`): the reason it gave, and whether it raised instead.
export type HookAnswer = { reason: KuraTypes.Reason?, raised: boolean }

-- Why a session releases its record (A30): what `released` and the last `beforeSave` say.
export type ReleaseReason = KuraTypes.EndReason

-- What the serializers made of the live values (`saveSession`): the stored slices, and the form of
-- each to keep.
export type Encoded = {
    stored: { [string]: unknown },
    forms: { [string]: SliceTypes.StoredForm },
    failures: { string },
}

return nil
