-- The data store port: the calls of Roblox's GlobalDataStore that the bench and the libraries use,
-- with the same names, arguments and results. The fake implements it; a thin wrapper over a real
-- GlobalDataStore satisfies it too, which is what lets the conformance suite run on both.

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

-- Returns the new value, or nil to cancel the write, then the user ids and the metadata the key
-- keeps: those it does not return are cleared. It must not yield.
export type Transform = (value: unknown, info: KeyInfo?) -> (unknown, { number }?, { [string]: unknown }?)

export type DataStore = {
    GetAsync: (self: DataStore, key: string) -> (unknown, KeyInfo?),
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
}

-- The service side: one atomic operation per call, no latency, no budget.
export type Backend = {
    -- A copy of the value, its key info, and a counter that changes on every write to the key.
    read: (store: string, key: string) -> (unknown, KeyInfo?, number),
    -- Throws on a value too large. The user ids and the metadata replace what the key had.
    write: (
        store: string,
        key: string,
        value: unknown,
        userIds: { number }?,
        writer: string,
        op: string,
        metadata: { [string]: unknown }?
    ) -> KeyInfo,
    remove: (store: string, key: string, writer: string) -> (unknown, KeyInfo?),
    writeCount: (store: string, key: string) -> number,
    versions: (store: string, key: string) -> { VersionInfo },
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
-- scenario narrows or widens the range, and `max = 0` turns the cache off.
export type CacheControl = {
    lifetime: Latency,
    sampleLifetime: () -> number,
}

export type Latency = { min: number, max: number }

export type FailWhen = "before" | "after"

export type FaultKind = "error" | "committedError" | "delay"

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
    -- Adds a rule and returns the function that removes it.
    add: (rule: FaultRule) -> () -> (),
    match: (kind: FaultKind, op: string, server: string, store: string, key: string) -> FaultRule?,
    sampleLatency: () -> number,
    -- The next call of `op` on `key` (in any store, from any server) fails once: "before" fails it
    -- without writing, "after" lets the write land and then fails the call. This is the form a
    -- game test can use without knowing the rules above.
    failNext: (op: string, key: string, when: FailWhen) -> (),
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
