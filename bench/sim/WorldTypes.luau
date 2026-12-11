-- Types of the simulated experience: its servers, its services and the world that holds them.
local DataStoreTypes = require("../fakes/DataStoreTypes")
local SimTypes = require("./SimTypes")

export type Message = { Data: unknown, Sent: number }

export type Connection = {
    Connected: boolean,
    Disconnect: (self: Connection) -> (),
}

-- Roblox's MessagingService, as one server sees it.
export type MessagingService = {
    PublishAsync: (self: MessagingService, topic: string, message: unknown) -> (),
    SubscribeAsync: (self: MessagingService, topic: string, callback: (message: Message) -> ()) -> Connection,
}

export type MessagingBus = {
    -- Probability that one delivery of a message is lost. Delivery is at most once.
    setLossChance: (chance: number) -> (),
    -- A server cut off from the service: it cannot publish and receives nothing.
    setBlocked: (server: string, blocked: boolean) -> (),
    -- Whether a message sent to a frozen server is lost (true) or delivered when it resumes.
    setDropWhileFrozen: (drop: boolean) -> (),
    connect: (server: string) -> MessagingService,
}

export type ServerStatus = "running" | "frozen" | "crashed" | "closed"

export type ServerOptions = {
    clock: SimTypes.ClockOptions?,
}

export type Server = {
    name: string,
    jobId: string,
    placeId: number,
    clock: SimTypes.Clock,
    -- Everything library code printed or warned, in order.
    log: { string },
    -- The globals library code runs with. Their values are whatever a Roblox script may read, and
    -- the libraries are untyped third-party code, so `any` is the type of this boundary.
    globals: { [string]: any },
    status: () -> ServerStatus,
    -- Runs the source of a module with this server's globals and returns what it returns. Call it
    -- from a thread of this server.
    loadModule: (bytecode: string, name: string) -> any,
    -- The request budgets of this server, by request type.
    budget: DataStoreTypes.ServerBudget,
    -- The handle of this server on a data store, as game code gets it from DataStoreService.
    getDataStore: (name: string) -> DataStoreTypes.DataStore,
    -- GetAsync with `UseCache = false`: what the service holds now, not what this server cached.
    getFresh: (name: string, key: string) -> (unknown, DataStoreTypes.KeyInfo?),
    -- The versions the service keeps of a key, oldest first (ListVersionsAsync with their values):
    -- one per UTC hour, and the current one.
    versions: (name: string, key: string) -> { DataStoreTypes.VersionInfo },
    -- GetVersionAtTimeAsync on the service (`DataStoreTypes.Backend.versionAt`).
    versionAt: (name: string, key: string, atMs: number) -> unknown,
    -- How many data store requests have left this server so far (a read served from the cache
    -- and a cancelled UpdateAsync send none).
    requests: () -> number,
    -- Starts a thread of this server.
    spawn: (fn: (...any) -> (), ...any) -> thread,
    -- Suspends the running thread for seconds of this server's own clock.
    sleep: (seconds: number) -> number,
    -- How many players this server believes it has; the request budgets follow it.
    playerCount: () -> number,
    playerJoined: (userId: number) -> (),
    playerLeft: (userId: number) -> (),
    -- The server stops for good, where it stands.
    crash: () -> (),
    -- `os.time` of the server jumps by `seconds`, forward or back, at this instant (the idea of
    -- sert's `drift` fault); `os.clock` does not move. Recorded as `clockJump`.
    jumpClock: (seconds: number) -> (),
    -- Every thread of the server stops, then resumes in any order.
    freeze: () -> (),
    thaw: () -> (),
    -- Runs the BindToClose callbacks, and kills the server when they are done or after 30 seconds.
    -- Yields until then. Returns the seconds it took and whether the callbacks finished in time.
    shutdown: () -> (number, boolean),
    -- `game.ServerRestartScheduled`: the platform announces that this server restarts no earlier
    -- than `seconds` from now. Each listener is called, in a thread of the server, with that time
    -- in seconds since the Unix epoch on the platform's clock, which no server's offset moves.
    announceRestart: (seconds: number) -> (),
    restartScheduled: (announced: (restartAt: number) -> ()) -> (),
}

export type WorldOptions = {
    limits: DataStoreTypes.Limits?,
    -- The scenario's stream, in place of the one the seed gives: an explored stream or a tape
    -- (`bench/explore`). The seven other streams stay the seed's.
    scenarioRandom: SimTypes.Prng?,
}

export type World = {
    seed: number,
    scheduler: SimTypes.Scheduler,
    history: SimTypes.History,
    backend: DataStoreTypes.Backend,
    faults: DataStoreTypes.Faults,
    -- The read cache of the servers: on by default, with lifetimes drawn from the seed.
    cache: DataStoreTypes.CacheControl,
    messaging: MessagingBus,
    -- The random source of the scenario script, and the one of the simulated players.
    scenarioRandom: SimTypes.Prng,
    gameRandom: SimTypes.Prng,
    servers: { Server },
    addServer: (name: string, options: ServerOptions?) -> Server,
    findServer: (name: string) -> Server?,
    -- Suspends the scenario for true seconds.
    sleep: (seconds: number) -> (),
    -- A unique id, never reused in the run.
    nextId: (prefix: string) -> string,
    -- Calls `observer` at each committed write, on the service, at the instant of the commit. The
    -- observer must not yield; it may start threads, crash a server or add a fault. Returns the
    -- function that stops it.
    watchCommits: (observer: (commit: DataStoreTypes.Commit) -> ()) -> () -> (),
    -- Players connected to the experience, for its budget.
    playerCount: () -> number,
}

export type ServerParts = {
    scheduler: SimTypes.Scheduler,
    history: SimTypes.History,
    backend: DataStoreTypes.Backend,
    faults: DataStoreTypes.Faults,
    cache: DataStoreTypes.CacheControl,
    experience: DataStoreTypes.ExperienceBudget,
    messaging: MessagingBus,
    limits: DataStoreTypes.Limits,
    ids: SimTypes.Prng,
}

export type GlobalsParts = {
    scheduler: SimTypes.Scheduler,
    server: string,
    jobId: string,
    placeId: number,
    clock: SimTypes.Clock,
    ids: SimTypes.Prng,
    log: { string },
    dataStoreService: { [string]: any },
    messagingService: MessagingService,
    bindToClose: (callback: () -> ()) -> (),
}

-- An engine signal (RBXScriptSignal): `Connect`, `Once`, `Wait`, and `Fire` for the fake that owns
-- it (`createSignal`). Listeners belong to library code and take whatever the signal carries,
-- hence `any`.
export type EngineConnection = { Connected: boolean, Disconnect: (self: any) -> () }

export type EngineSignal = {
    Connect: (self: EngineSignal, listener: (...any) -> ()) -> EngineConnection,
    Once: (self: EngineSignal, listener: (...any) -> ()) -> EngineConnection,
    Wait: (self: EngineSignal) -> ...any,
    Fire: (self: EngineSignal, ...any) -> (),
}

return nil
