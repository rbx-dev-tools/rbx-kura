-- Types of the Studio test layer (docs/studio.md): the engine a Studio server hands to the
-- harness, the small game the scenarios play, the scenarios and the plan a runner follows.
--
-- Nothing here names a Roblox API. `place/robloxEngine.luau` builds the `Engine` from the real
-- services, so every other module of this folder is plain Luau and runs in Lune on the memory world
-- as well.
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local TestingTypes = require("../../src/testing/TestingTypes")

-- Where the records of a run live: the experience's data stores when Studio may reach them, or a
-- memory world inside the playtest server when Studio API access is off for the universe.
export type Storage = "real" | "memory"

export type Engine = {
    -- The ports of the core over this server. Each call makes a new job id, so a second instance
    -- stands for another server.
    makeServices: () -> ServiceTypes.Services,
    -- Whether DataStoreService answers here, and the error when it does not.
    reachDataStores: () -> (boolean, string),
    -- The user ids of the players in the server now.
    playerIds: () -> { number },
    -- Shows a number to every client, in the player's leaderstats: the public face of a record.
    publish: (userId: number, stat: string, value: number) -> (),
    bindToClose: (callback: () -> ()) -> (),
    -- Prints a line, and sends it to the runner's sink when one is set (`setSink`).
    report: (line: string) -> (),
    setSink: (url: string) -> (),
    -- The ids of the places of this experience.
    placeIds: () -> { number },
    -- Data store listing and removal, for the cleanup of a run on real data stores.
    listStores: (prefix: string) -> { string },
    listKeys: (store: string) -> { string },
    removeKey: (store: string, key: string) -> (),
    -- What DataStoreService:GetRequestBudgetForRequestType answers now, by request type.
    budgets: () -> { [string]: number },
    -- Milliseconds since the Unix epoch on the machine's clock: every server of one Studio test
    -- runs on the same machine, so two of them can compare these.
    wallMillis: () -> number,
    -- Sends a player to a place of the experience with `TeleportService:TeleportAsync`, the data
    -- in its teleport data. Yields; raises when the teleport could not start.
    teleport: (placeId: number, userId: number, data: TeleportNote) -> (),
    -- Calls `failed` on every `TeleportInitFailed`, with the user id and what Roblox said.
    onTeleportFailed: (failed: (userId: number, message: string) -> ()) -> (),
    -- Calls `joined` for each player present and each one who joins, with the teleport data the
    -- player came with (nil after a plain join). It comes from the client: never trust it.
    onJoined: (joined: (userId: number, data: unknown) -> ()) -> (),
    -- The teleport data a player present came with, nil when none.
    joinData: (userId: number) -> unknown,
}

-- What a player teleported by the `teleport` scenario carries: which run the arrival server is
-- part of, and the machine's clock when the departure asked for the teleport and when it sent
-- the player. Nothing of value (requirement E9): the arrival reads the coins from the record.
export type TeleportNote = { studioRun: string, askedAt: number, sentAt: number }

export type Coins = { balance: number }

export type Profile = { visits: number, secret: string }

export type EventKind = "joined" | "loaded" | "left" | "released" | "lost" | "kicked"

-- What the game saw happen to a player, with the local clock.
export type Event = { kind: EventKind, id: number, how: string, at: number }

-- The test game: one instance of the library, bound to the players of the server.
export type TestGame = {
    playerData: PlayerDataTypes.PlayerData,
    services: ServiceTypes.Services,
    coins: PlayerDataTypes.Slice<Coins>,
    profile: PlayerDataTypes.Slice<Profile>,
    storage: Storage,
    -- Seconds every UpdateAsync waits before it is sent: a slow data store on demand.
    slow: { seconds: number, inFlight: number },
    events: { Event },
    -- Another instance of the game over the same storage, on another job id: the server a player
    -- arrives on.
    makeArrival: (freezeValues: boolean?) -> PlayerDataTypes.PlayerData,
    memoryWorld: TestingTypes.MemoryWorld?,
    -- The local clock when the game was created, before the players present were bound.
    startedAt: number,
}

-- What a record holds in its storage now (`readStored`): its coins, and the session holding it.
export type Stored = { found: boolean, balance: number?, holder: string? }

export type Fact = string | number | boolean

-- What one phase of a scenario found.
export type Verdict = { ok: boolean, detail: string, facts: { [string]: Fact } }

-- What the phases of one scenario hand to each other.
export type Memo = {
    -- The players the scenario follows, and the balance each must keep.
    ids: { number },
    expected: { [number]: number },
    -- When the phase that started the wait began, on the local clock.
    since: number,
    notes: { [string]: Fact },
}

-- What a phase is given: the game of the run, and the memo of its scenario.
export type Stage = {
    engine: Engine,
    game: TestGame,
    runId: string,
    memo: Memo,
}

export type Phase = (stage: Stage) -> Verdict

export type ScenarioName =
    "rejoin"
    | "slowLeave"
    | "closeSaves"
    | "crowd"
    | "devChecks"
    | "clientView"
    | "teleport"
    | "returnVisit"

-- One step of the plan a runner follows, through the tools of the Studio MCP server.
export type Action =
    { kind: "start", clients: number }
    -- A solo playtest (Studio's Play): one client, the Studio account itself. Only there does a
    -- teleport go through.
    | { kind: "solo" }
    | { kind: "soloStop" }
    | { kind: "configure" }
    | { kind: "phase", phase: string, seconds: number }
    | { kind: "leave", client: string }
    | { kind: "add", clients: number }
    | { kind: "client", client: string }
    | { kind: "stop" }
    | { kind: "sink", phase: string }

export type Scenario = {
    name: ScenarioName,
    -- What passing proves, in one sentence.
    proves: string,
    plan: { Action },
    phases: { [string]: Phase },
}

-- The engine of the specs of this folder (`createFakeEngine`): a memory world and players the
-- spec makes join and leave.
export type FakeEngine = {
    engine: Engine,
    -- A player joins, with the teleport data of a player arriving from another place.
    join: (userId: number, data: TeleportNote?) -> (),
    leave: (userId: number) -> (),
    -- Runs the BindToClose callbacks of the first server, as stopping the playtest does.
    close: () -> (),
    shown: { [number]: number },
    lines: { string },
    -- Every teleport sent, in order.
    teleported: { { placeId: number, userId: number, data: TeleportNote } },
}

-- One call of a tool of the Studio MCP server.
export type Call = { tool: string, arguments: { [string]: unknown }, note: string }

export type Harness = {
    -- Creates the game of the run on this server, once. Returns the storage it chose.
    configure: (runId: string, sink: string?) -> string,
    -- Starts a phase in a thread of its own; `finished` and `result` follow it.
    start: (scenario: string, phase: string) -> string,
    finished: (scenario: string, phase: string) -> boolean,
    -- The verdict as JSON, or nil while the phase runs.
    result: (scenario: string, phase: string) -> string?,
}

return nil
