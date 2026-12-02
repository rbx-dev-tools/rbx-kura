-- Types of the invariant checker: the facts read once from a recorded history, and the report the
-- checks fill.
local AdapterTypes = require("../adapters/AdapterTypes")
local DataStoreTypes = require("../fakes/DataStoreTypes")
local GameTypes = require("../game/GameTypes")
local SimTypes = require("../sim/SimTypes")

-- A breach of a guarantee. `id` is the requirement id (P1, T1, ...); `rule` says which check.
export type Violation = {
    id: string,
    rule: string,
    t: number,
    server: string?,
    user: number?,
    detail: string,
}

-- One committed write to a profile key, read through the adapter.
export type ProfileCommit = {
    seq: number,
    t: number,
    server: string,
    key: string,
    user: number?,
    stored: AdapterTypes.StoredProfile,
    -- The player data as stable text, "" when the value holds none: equal texts, equal data.
    dataText: string,
    -- The server that holds the lock after this write, when the lock lives in the key.
    holder: string?,
    -- When the call that made the write was made, when the store knows it; else when it landed.
    calledAt: number,
}

export type Interval = { from: number, to: number }

-- The build a server runs, as its game recorded it.
export type ServerBuild = {
    name: string,
    storeVersion: number,
    acknowledgedReset: boolean,
    migrations: { [string]: boolean },
    -- The same migrations, in the order the build runs them.
    steps: { string },
    seq: number,
}

-- What the stores hold at one moment: the profiles and the chest, each profile key as the adapter
-- reads it, and the ids of the transfers and orders that wait in a record (value in transit).
export type FinalState = {
    profiles: { [number]: GameTypes.GameData },
    chest: GameTypes.ChestData,
    stored: { [number]: AdapterTypes.StoredProfile },
    transit: { [string]: boolean },
}

-- The first write of a decision key: when, and by which server.
export type Decided = { seq: number, server: string }

export type Facts = {
    adapter: AdapterTypes.Adapter,
    events: { SimTypes.Event },
    -- Whether the scenario promises that no progress is lost.
    lossless: boolean,
    failures: { SimTypes.Failure },
    -- When the run came to rest.
    restAt: number,
    -- Writes to each profile key, in order.
    commits: { [string]: { ProfileCommit } },
    -- When each server stopped for good (crash or end of shutdown).
    endedAt: { [string]: number },
    -- When each server was frozen.
    frozen: { [string]: { Interval } },
    -- What the data stores hold at rest.
    finalProfiles: { [number]: GameTypes.GameData },
    finalChest: GameTypes.ChestData,
    -- What each profile key holds at rest, as the adapter reads it.
    finalStored: { [number]: AdapterTypes.StoredProfile },
    -- Ids of the transfers and orders that wait, at rest, in a record: value in transit.
    finalTransit: { [string]: boolean },
    -- What the stores hold once the rest pass (`restPass`) is over: every player came back once and
    -- the sweep ran. The same as at rest for an adapter without a sweep. Only T6 and the
    -- conservation of value judge it.
    settled: FinalState,
    -- The keys of the adapter's decision store that hold a decision once the rest pass is over, and
    -- the first write of each decision key before rest.
    decisionsLeft: { [string]: boolean },
    decidedAt: { [string]: Decided },
    -- Ids of the gifts and trades whose transaction ended abandoned: nothing left a profile.
    abandoned: { [string]: boolean },
    -- Every commit to a profile key, by the sequence number of its event.
    commitAt: { [number]: ProfileCommit },
    builds: { [string]: ServerBuild },
    -- The players whose record a tool erased, with the sequence number of the erasure. What they
    -- owned is gone on purpose: it is neither lost data nor a broken transfer.
    erasedAt: { [number]: number },
    -- The players whose record a tool restored to an older version, with the sequence number of the
    -- last restore. Their data went back on purpose: what they received or were granted since that
    -- version is gone with it (X2), which is neither a broken transfer nor a lost receipt.
    restoredAt: { [number]: number },
    -- The sequence numbers of the joins that start their player from the defaults, on a server
    -- whose build has `freshOnJoin` (A34): every join there but a teleport arrival. Each player of
    -- one is also in `erasedAt`, since what they had is gone on purpose.
    freshJoins: { [number]: boolean },
    -- The stores at rest, for the checks that read keys no event names: the records of a player
    -- beyond the profile (N8). Absent from facts a spec builds by hand.
    backend: DataStoreTypes.Backend?,
    -- The server holding the profile of `user` at time `t` (after the events of sequence `seq` at
    -- most): the lock in the key when the library keeps one there, else the last server that
    -- loaded the profile.
    holderAt: (user: number, seq: number) -> string?,
}

export type Metrics = {
    -- Seconds each superseded session stayed served, one entry per stale window.
    staleWindows: { number },
    maxStaleSeconds: number,
    -- Progress a player had seen and that a later load, or the final state, did not have.
    dataLostSeconds: number,
    dataLostActions: number,
    itemsLost: number,
    coinsDuplicated: number,
    coinsDestroyed: number,
    -- Coins debited whose credit still waits in an outbox or an inbox at rest.
    coinsInTransit: number,
    -- Records still prepared for a transaction at rest, before the rest pass resolves them.
    preparedAtRest: number,
    loads: number,
    loadFailures: number,
    maxLoadSeconds: number,
    kicks: number,
    maxShutdownSeconds: number,
    shutdownsKilled: number,
    -- Writes that landed while the call raised, and what the library then reported for them.
    erroredWrites: number,
    erroredWritesRecognised: number,
    -- Whether the library records enough in the key to recognise such a write as its own.
    recognisesOwnWrite: boolean,
    -- Releases that landed on the key but were not reported as saved.
    releasesMisreported: number,
    releases: number,
    threadErrors: number,
    -- Over the spans a scenario brackets for it (`checkRenewalBudget`): the largest share the
    -- writes of a server took of the write budget of the experience and of its own budget, and
    -- the requests that met a throttle code.
    writeShare: number,
    serverWriteShare: number,
    throttled: number,
}

-- One measure of `Metrics` and how the summary of a sweep folds it over the seeds, into the field
-- `into` of `SweepTypes.ScenarioSummary`: added up, the largest, true when any seed's is, or (a
-- list of numbers) kept in the digests of each run only. `InvariantFormat.METRICS` lists them all.
export type MetricFold =
    { name: string, fold: "sum", into: string }
    | { name: string, fold: "max", into: string }
    | { name: string, fold: "any", into: string }
    | { name: string, fold: "list" }

export type Report = {
    violations: { Violation },
    metrics: Metrics,
}

export type Check = (facts: Facts, report: Report) -> ()

return nil
