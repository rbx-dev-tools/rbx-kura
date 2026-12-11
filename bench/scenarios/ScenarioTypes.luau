-- Types of the scenarios: the stories every library is run through, one seed at a time.
local AdapterTypes = require("../adapters/AdapterTypes")
local GameTypes = require("../game/GameTypes")
local SimTypes = require("../sim/SimTypes")
local WorldTypes = require("../sim/WorldTypes")

-- The tools of the library, run from a machine that is not a game server. Each call yields until
-- the tool is done, records it in the history and returns whether it did what was asked. A
-- scenario only calls the ones whose capability it lists in `needs`.
export type StageTools = {
    erase: (userId: number) -> boolean,
    refund: (userId: number, purchaseId: string) -> boolean,
    -- Capability `orders`: places an order of `kind` in the player's record, from a game server's
    -- instance or by the order tool over Open Cloud, and answers its id once the record holds it,
    -- nil when the tool gave up (the order may still have landed). Recorded as the tool
    -- `order<Kind>` (`orderGrant`, `orderHold`, `orderLift`), with the order id and the coins.
    order: (userId: number, kind: AdapterTypes.OrderKind, via: AdapterTypes.OrderPath) -> string?,
    -- Capability `restore`: restores the player's record to the oldest version its key keeps
    -- (X2), the current one when the key keeps no other. False while a server holds the record.
    restore: (userId: number) -> boolean,
    -- Capability `repair`: puts a fixed record in place of a corrupt one (I4).
    repair: (userId: number) -> boolean,
    -- Turns on the switches of the newest pair of versions of `build` (capability `twoStep`), or,
    -- with `back`, rolls `build` back to that build. Recorded as the tool `rollOut` or `rollBack`,
    -- with the pair `serializer<c>.v<m>` that `build` writes newest.
    rollOut: (build: GameTypes.Build, back: GameTypes.Build?) -> boolean,
    sweep: () -> boolean,
}

-- What a scenario script works with. It runs as the director thread of the world.
export type Stage = {
    world: WorldTypes.World,
    platform: GameTypes.Platform,
    adapter: AdapterTypes.Adapter,
    -- The scenario's own random source.
    random: SimTypes.Prng,
    -- Starts a server and its game, on the given build or on the default one.
    server: (name: string, options: WorldTypes.ServerOptions?, build: GameTypes.Build?) -> WorldTypes.Server,
    -- Makes a player act now, on a thread of the server.
    act: (server: string, userId: number, action: string, args: GameTypes.ActionArgs?) -> (),
    -- Runs `fn` in one thread of the server and waits for it to end: for what a server does in a row.
    onServer: (server: string, fn: () -> ()) -> (),
    -- Lets true seconds pass.
    sleep: (seconds: number) -> (),
    -- Waits until the game of `server` serves the player, or until `timeout` seconds passed.
    -- Returns whether it does.
    waitServed: (userId: number, server: string, timeout: number) -> boolean,
    tools: StageTools,
    -- Changes the stored player data of a record nobody holds, as a tool or a build the scenario
    -- does not run would leave it. Yields until the write is done.
    tamper: (userId: number, change: (data: { [unknown]: unknown }) -> ()) -> (),
}

export type Scenario = {
    name: string,
    -- One line for the tables of the documentation.
    summary: string,
    -- Requirement ids the scenario is there for.
    proves: { string },
    -- The capabilities of `AdapterTypes.Adapter.capabilities` the scenario cannot run without.
    needs: { string },
    -- True when nothing in the story may cost a player progress: any progress lost is a breach of
    -- P4 (a player who changes server finds everything).
    lossless: boolean,
    run: (stage: Stage) -> (),
}

-- How often each trouble comes in the body of a soup (`runSoup`): out of the hundred values a step
-- rolls, how many crash a server, how many freeze one, how many start a short outage (in that
-- order); the rest move players. `lossChance`, when set, is the loss of messages for the run.
export type SoupPlan = {
    crashRolls: number,
    freezeRolls: number,
    outageRolls: number,
    lossChance: number?,
}

-- What a run may take of the host: real seconds, and megabytes of the Luau heap of the process.
export type RunLimits = { seconds: number, heapMB: number }

-- Why a run was abandoned before it came to rest: past its real seconds, past its megabytes of
-- heap, or still not at rest at the end of the virtual time it is given. `abandonRun` raises it.
export type RunAbandoned =
    { kind: "timeLimit", scenario: string, seed: number, seconds: number }
    | { kind: "heapLimit", scenario: string, seed: number, megabytes: number }
    | { kind: "notAtRest", scenario: string, seed: number, virtualSeconds: number }

-- What a run may change in the world before the story starts.
export type RunOptions = {
    -- Turns the read cache of the servers off: every read is a request. For comparisons.
    cacheOff: boolean?,
    -- What the run may take of the host before it is abandoned with an error: seconds of real time
    -- and megabytes of Luau heap. `SimFormat.RUN_LIMITS` when not given.
    limits: RunLimits?,
    -- The scenario's stream, in place of the seed's: an explored stream or a tape (`bench/explore`).
    scenarioRandom: SimTypes.Prng?,
}

export type RunResult = {
    scenario: string,
    adapter: AdapterTypes.Adapter,
    seed: number,
    world: WorldTypes.World,
    lossless: boolean,
    -- False when the adapter lacks a capability the scenario needs: nothing was run.
    applicable: boolean,
    -- The first capability that is missing, when not applicable.
    missing: string?,
    -- Virtual seconds the run covered and scheduler steps it took.
    seconds: number,
    steps: number,
}

return nil
