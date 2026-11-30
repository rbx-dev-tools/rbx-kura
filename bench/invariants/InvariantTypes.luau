-- Types of the invariant checker: the facts read once from a recorded history, and the report the
-- checks fill.
local AdapterTypes = require("../adapters/AdapterTypes")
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
}

export type Interval = { from: number, to: number }

export type Facts = {
    adapter: AdapterTypes.Adapter,
    events: { SimTypes.Event },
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
}

export type Report = {
    violations: { Violation },
    metrics: Metrics,
}

export type Check = (facts: Facts, report: Report) -> ()

return nil
