-- Types of the run of the core on real servers: what a task needs from its server, what it sends
-- back, and what the runner makes of it.
--
-- Nothing here names a Roblox API. The script of the Luau execution task
-- (`bench/cloud/task/realcore.luau`) builds the `Engine` from the real services, through the core's
-- own `createRobloxServices`, so every module of this folder is plain Luau and runs in Lune on the
-- simulated servers as well.
local NamingTypes = require("../../src/core/naming/NamingTypes")
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local SharedTypes = require("../../src/modules/shared/SharedTypes")

export type Id = PlayerDataTypes.Id

export type Engine = {
    -- The ports of the core over this server.
    services: ServiceTypes.Services,
    -- The wall clock in milliseconds: the only date an event carries across servers.
    nowMs: () -> number,
    encode: (value: unknown) -> string,
    print: (line: string) -> (),
    -- What is left of the request budget of this server for a request type ("UpdateAsync",
    -- "SetIncrementAsync", "GetAsync"), when the engine can tell.
    budget: ((requestType: string) -> number)?,
}

export type Options = {
    -- What the store names of this run are derived from.
    runId: string,
    -- "A", "B" or "C": which part this task plays.
    role: string,
}

export type Fields = { [string]: unknown }

-- One line a task sends. `at` is the wall clock of its server in milliseconds, `t` the seconds
-- since its task started, on the clock the core itself reads.
export type Event = {
    kind: "event",
    role: string,
    scenario: string,
    name: string,
    -- Counts the events of this task: two of them can carry the same clocks.
    n: number,
    at: number,
    t: number,
    fields: Fields,
}

-- The one slice of the run.
export type Progress = { coins: number, visits: { string } }

-- The slice of the instance in the `unlocked` mode (C3): data with no value, no owner, no lease.
export type Settings = { volume: number, by: string }
-- The value of the `shared` scenario: a counter every role adds to (requirement P6).
export type Counter = { count: number }

-- What the wire does to one `UpdateAsync` of a key: "landThenRaise" lets the write land and makes
-- the call raise, "hold" keeps the call back for some seconds before it is sent.
export type WireStep = { kind: string, seconds: number }

-- The ports of a server with a hand on its data store calls, key by key: how a task plays a
-- server that is cut off, or a call that raises after it landed.
export type Wire = {
    services: ServiceTypes.Services,
    -- While cut, every call on the key raises and nothing is sent.
    cut: (store: string, key: string, cut: boolean) -> (),
    -- The next `UpdateAsync` calls on the key take these steps, one each, in order.
    plan: (store: string, key: string, steps: { WireStep }) -> (),
    -- How many calls on the key raised after landing so far.
    raised: (store: string, key: string) -> number,
}

-- The marks the tasks leave for each other in a store of the run: all that coordinates them.
export type Sync = {
    mark: (name: string, value: string?) -> boolean,
    -- The value of the mark, or nil when it is not there.
    peek: (name: string) -> string?,
    -- Yields until the mark is there or `seconds` passed.
    await: (name: string, seconds: number) -> string?,
}

export type Stage = {
    role: string,
    engine: Engine,
    playerData: PlayerDataTypes.PlayerData,
    progress: PlayerDataTypes.Slice<Progress>,
    -- A second instance of the core on the same server, in the `unlocked` mode, and its slice.
    unlocked: PlayerDataTypes.PlayerData,
    settings: PlayerDataTypes.Slice<Settings>,
    wire: Wire,
    sync: Sync,
    emit: (scenario: string, name: string, fields: Fields) -> (),
    -- Seconds since the task started, and seconds left of its budget.
    elapsed: () -> number,
    left: () -> number,
    wait: (seconds: number) -> (),
    -- What is left of a request budget of this server, nil when the engine cannot tell.
    budget: (requestType: string) -> number?,
    -- Each of these makes the call and sends an event with what it answered and how long it took.
    load: (scenario: string, id: Id) -> PlayerDataTypes.Session?,
    save: (scenario: string, id: Id) -> string,
    -- Saves until the core answers `Saved`, three times at most, a second apart. A save can answer
    -- `Failed` with nothing wrong: its transform was given a value this server had cached, cancelled
    -- on it, and the read without the cache disagreed (design 6.5). The core tries again too.
    settle: (scenario: string, id: Id) -> string,
    release: (scenario: string, session: PlayerDataTypes.Session) -> string,
    -- Adds coins and a visit to the record in memory. False when the core refused.
    add: (id: Id, coins: number, visit: string?) -> boolean,
    read: (id: Id) -> Progress?,
    -- Sends what the key holds now, read without the cache and past the wire.
    snapshot: (scenario: string, label: string, id: Id) -> (),
    -- Yields until the core fired the signal for this record, with this value when one is given,
    -- or `seconds` passed.
    awaitSignal: (name: string, id: Id, seconds: number, value: string?) -> boolean,
    -- The counter of the `shared` scenario, its one operation, and where its key is.
    counter: SharedTypes.Shared<Counter>,
    hatch: SharedTypes.Operation<nil, nil, Counter>,
    counterName: NamingTypes.Name,
    -- The trade, on the role that plays it only.
    trade: StageTrade?,
}

-- The trade of the run, on the role that plays it (`createStageTrade`): coins from one record to
-- another through the transactions module, and whether its built-in store still holds the
-- decision key of a transaction (nil when the read failed).
export type StageTrade = {
    trade: (from: Id, to: Id, coins: number) -> PlayerDataTypes.Pending<nil>,
    decision: (transaction: string) -> boolean?,
}

-- One scenario as one role plays it.
export type RoleScript = {
    scenario: string,
    -- The seconds it may take: it is skipped when the task has less left.
    needs: number,
    run: (stage: Stage) -> (),
}

export type Verdict = "pass" | "fail" | "inconclusive"

export type ScenarioReport = {
    scenario: string,
    verdict: Verdict,
    -- Why it failed, then why it could not be decided.
    failures: { string },
    doubts: { string },
    notes: { string },
    measures: { [string]: number },
}

-- What a check writes its findings into.
export type Findings = {
    fail: (text: string) -> (),
    doubt: (text: string) -> (),
    note: (text: string) -> (),
    measure: (name: string, value: number) -> (),
    report: () -> ScenarioReport,
}

export type Judgement = {
    reports: { ScenarioReport },
    -- Errors the library reported as defects, by role.
    defects: { string },
    -- What each role said of its server when it started.
    servers: { string },
    -- What became of the record a task left held when it ended.
    taskEnd: string,
    -- The roles that sent their last event.
    done: { string },
    events: number,
}

return nil
