-- The data store port: the calls of Roblox's GlobalDataStore that the bench and the libraries use,
-- with the same names, arguments and results. The fake implements it; a thin wrapper over a real
-- GlobalDataStore satisfies it too, which is what lets the conformance suite run on both.
local SimTypes = require("../sim/SimTypes")

export type KeyInfo = {
    -- The version the key holds.
    Version: string,
    -- Milliseconds since the Unix epoch, on the service clock.
    CreatedTime: number,
    UpdatedTime: number,
    GetUserIds: (self: KeyInfo) -> { number },
    GetMetadata: (self: KeyInfo) -> { [string]: unknown },
}

-- What `SetAsync` takes as its options: Roblox's DataStoreSetOptions, of which only the metadata
-- is read.
export type SetOptions = {
    GetMetadata: (self: SetOptions) -> { [string]: unknown },
}

-- Returns the new value, or nil to cancel the write, then the user ids (`{ number }?`) and the
-- metadata (`{ [string]: unknown }?`) the key keeps: those it does not return are cleared. It must
-- not yield. The results are a variadic pack because a transform that returns the value alone is
-- the common case, and the new type solver does not take a function that returns one value for
-- one that returns three, optional or not. The fake narrows what comes back.
export type Transform = (value: unknown, info: KeyInfo?) -> ...unknown

-- What `GetAsync` takes as its options: Roblox's DataStoreGetOptions. `UseCache = false` asks the
-- service for the value it holds now instead of the one this server cached.
export type GetOptions = {
    UseCache: boolean,
}

export type DataStore = {
    GetAsync: (self: DataStore, key: string, options: GetOptions?) -> (unknown, KeyInfo?),
    SetAsync: (self: DataStore, key: string, value: unknown, userIds: { number }?, options: SetOptions?) -> string,
    UpdateAsync: (self: DataStore, key: string, transform: Transform) -> (unknown, KeyInfo?),
    RemoveAsync: (self: DataStore, key: string) -> (unknown, KeyInfo?),
}

-- One stored version of a key: the current one, or an hourly backup.
export type VersionInfo = {
    version: string,
    createdMs: number,
    value: unknown,
}

-- A committed write, as the service saw it.
export type Commit = {
    store: string,
    key: string,
    writer: string,
    op: string,
    -- A private copy of what the key holds after the write; nil after a removal.
    value: unknown,
    -- When the call that wrote it was made on its server (`SetAsync`, `UpdateAsync`), when known:
    -- the write may land a whole latency later.
    calledAt: number?,
}

-- The service side: one atomic operation per call, no latency, no budget.
export type Backend = {
    -- A copy of the value, its key info, and a counter that changes on every write to the key.
    read: (store: string, key: string) -> (unknown, KeyInfo?, number),
    -- Throws on a value too large. The user ids and the metadata replace what the key had. `bytes`
    -- is the size of the value as stored (`storedSize`) when the caller already measured it (the
    -- data store does, to refuse what it cannot keep), so it is not encoded twice.
    write: (
        store: string,
        key: string,
        value: unknown,
        userIds: { number }?,
        writer: string,
        op: string,
        metadata: { [string]: unknown }?,
        bytes: number?,
        calledAt: number?
    ) -> KeyInfo,
    remove: (store: string, key: string, writer: string) -> (unknown, KeyInfo?),
    writeCount: (store: string, key: string) -> number,
    versions: (store: string, key: string) -> { VersionInfo },
    -- GetVersionAtTimeAsync: the value of the newest version made at `atMs` or before, among those
    -- made at least `VERSION_AT_LAG_MS` ago (requirements section 0); nil for a removal.
    versionAt: (store: string, key: string, atMs: number) -> unknown,
    -- The keys of a store that hold a value, sorted.
    keys: (store: string) -> { string },
}

export type Limits = {
    experienceBase: number,
    experienceReadPerPlayer: number,
    experienceWritePerPlayer: number,
    serverBase: number,
    serverPerPlayer: number,
    -- How many minutes of its rate a server's budget holds when the server starts, and at most.
    serverStartMinutes: number,
    serverCapMinutes: number,
    queueLength: number,
    keyBytesPerMinute: number,
    valueBytes: number,
}

export type TokenBucket = {
    available: () -> number,
    take: (count: number) -> boolean,
    -- Seconds until `count` tokens are there; 0 when they already are.
    secondsUntil: (count: number) -> number,
}

-- What a request draws from the experience budget.
export type Cost = { read: boolean, write: boolean }

export type ExperienceBudget = {
    -- Takes what the call costs, or takes nothing and names the budget that is exhausted.
    take: (cost: Cost) -> string?,
    availableReads: () -> number,
    availableWrites: () -> number,
}

-- The budgets of one server, one per request type as `GetRequestBudgetForRequestType` names them:
-- GetAsync, SetIncrementAsync (SetAsync and RemoveAsync draw on it) and UpdateAsync.
export type ServerBudget = {
    -- Takes one request from the budget of each type, waiting in the queue of `op` while the server
    -- is over its rate. Throws at once when that queue is full.
    acquire: (op: string, requestTypes: { string }) -> (),
    queued: (op: string) -> number,
    -- What the budget of a request type holds now.
    available: (requestType: string) -> number,
}

-- The read cache of a server: a value it read or wrote is served again, without a request, for a
-- few seconds. How long each cached value lives is drawn from the seed within `lifetime`; a
-- scenario narrows or widens the range, and `max = 0` turns the cache off. `stores` gives some
-- data stores, by name, a range of their own in place of `lifetime` (empty unless a scenario sets
-- one): one draw per cached value either way, so a run that sets none draws as before.
export type CacheControl = {
    lifetime: Latency,
    stores: { [string]: Latency },
    sampleLifetime: (store: string) -> number,
}

export type Latency = { min: number, max: number }

-- "before" fails the call without writing, "after" lets the write land and then fails the call,
-- "late" fails the call while the write is still on its way and lands later.
export type FailWhen = "before" | "after" | "late"

-- `error`: the call fails before anything is written. `committedError`: the write commits, then
-- the call fails. `lateCommit`: the call fails after its round trip while the write is still on
-- its way on a thread of the service, and lands later (`Faults.lateness`); an `UpdateAsync` that
-- finds the key moved meanwhile runs its transform again on what the key holds then. `delay`: the
-- call is held for extra seconds. `rerunTransform`: an `UpdateAsync` transform is run one extra
-- time, on a copy of the same value, before the run that counts, and that extra result is dropped.
export type FaultKind = "error" | "committedError" | "lateCommit" | "delay" | "rerunTransform"

-- An injected failure. Every field that is set must match for the rule to apply.
export type FaultRule = {
    kind: FaultKind,
    op: string?,
    server: string?,
    store: string?,
    key: string?,
    -- Probability that a matching call is hit; 1 when absent.
    chance: number?,
    -- How many calls the rule hits before it removes itself; unlimited when absent.
    count: number?,
    -- Extra seconds, for a delay.
    seconds: number?,
    message: string?,
}

export type Faults = {
    -- Round trip of one request, drawn per call.
    latency: Latency,
    -- How long after it reached the service a write hit by `lateCommit` lands, drawn per hit from
    -- the stream of the faults.
    lateness: Latency,
    -- Adds a rule and returns the function that removes it.
    add: (rule: FaultRule) -> () -> (),
    match: (kind: FaultKind, op: string, server: string, store: string, key: string) -> FaultRule?,
    sampleLatency: () -> number,
    -- The extra seconds of one `lateCommit` hit, within `lateness`.
    sampleLateness: () -> number,
    -- The next call of `op` on `key` (in any store, from any server) fails once: "before" fails it
    -- without writing, "after" lets the write land and then fails the call, "late" fails it while
    -- the write is on its way and lands later. This is the form a game test can use without
    -- knowing the rules above.
    failNext: (op: string, key: string, when: FailWhen) -> (),
}

-- Whose limit a throttled request ran into (requirements section 0).
export type ThrottleLevel = "experience" | "server"

export type DataStoreContext = {
    scheduler: SimTypes.Scheduler,
    backend: Backend,
    faults: Faults,
    cache: CacheControl,
    experience: ExperienceBudget,
    budget: ServerBudget,
    -- Counts the requests that left the server.
    sent: { count: number },
    -- Called when the data store refuses a value: one it cannot keep, or one too large.
    refused: (op: string, store: string, key: string) -> (),
    -- Called when a request fails with a throttle code: the experience budget is empty, or the
    -- queue of the server is full.
    throttled: (op: string, store: string, key: string, level: ThrottleLevel) -> (),
    -- Called when a request waited in the queue of the server for its budget, with the seconds.
    queued: ((op: string, store: string, key: string, seconds: number) -> ())?,
    server: string,
}

-- The header of a zstd frame (readFrameHeader).
export type FrameHeader = {
    -- Bytes from the magic number to the first block.
    length: number,
    -- The frame header descriptor byte.
    descriptor: number,
    singleSegment: boolean,
    checksum: boolean,
    -- The size of the content, when the frame declares it.
    contentSize: number?,
}

return nil
