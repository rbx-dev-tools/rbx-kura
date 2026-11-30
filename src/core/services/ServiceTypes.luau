-- The ports of the core (design 3). The core never names a Roblox global: every service comes in
-- through this table, so the same code runs in Roblox, in Lune specs and in the bench (A8).

-- DataStoreKeyInfo, as much of it as the core reads.
export type KeyInfo = {
    Version: string,
    -- Milliseconds since the Unix epoch, on the clock of the data store service.
    CreatedTime: number,
    UpdatedTime: number,
    GetUserIds: (self: KeyInfo) -> { number },
    GetMetadata: (self: KeyInfo) -> { [string]: unknown },
}

-- Returns the new value, or nil to cancel the write, then the user ids and the metadata the key
-- keeps: those it does not return are cleared. It must not yield.
export type Transform = (value: unknown, info: KeyInfo?) -> (unknown, { number }?, { [string]: unknown }?)

-- The calls of GlobalDataStore the core makes, with the same names, arguments and results.
export type DataStore = {
    UpdateAsync: (self: DataStore, key: string, transform: Transform) -> (unknown, KeyInfo?),
    -- Only for copies outside records (the quarantine): never on a record.
    SetAsync: (self: DataStore, key: string, value: unknown) -> string,
}

export type DataStores = {
    get: (name: string) -> DataStore,
    -- GetAsync with UseCache = false: the value the service holds now, not the one this server
    -- cached (design 6.5).
    getFresh: (name: string, key: string) -> (unknown, KeyInfo?),
}

export type Tasks = {
    -- Starts `fn` in a new thread.
    spawn: (fn: () -> ()) -> (),
    -- Runs `fn` after `seconds`; returns its cancel.
    delay: (seconds: number, fn: () -> ()) -> () -> (),
    wait: (seconds: number) -> number,
    -- The thread form of `task.spawn`: resumes a thread parked with `coroutine.yield`, at once,
    -- with `arrived`. Every wait of the library is woken through it, never by `coroutine.resume`,
    -- so the engine sees a thread of the game end when it returns (requirement E12).
    resume: (waiter: thread, arrived: boolean) -> (),
}

export type Server = {
    -- Made up in Studio, where JobId is empty.
    jobId: string,
    placeId: number,
    -- The place version, or what the game gives.
    build: string,
    isStudio: boolean,
    bindToClose: (callback: () -> ()) -> (),
}

-- Only bindPlayers uses it. Nothing in the core is keyed by a Player.
export type PlayersPort = {
    -- Calls `joined` for each player present and each arrival. `left` registers what to call when
    -- that visit ends. Returns the function that stops observing.
    observe: (joined: (userId: number, left: (onLeft: () -> ()) -> ()) -> ()) -> () -> (),
    kick: (userId: number, message: string) -> (),
}

export type Services = {
    dataStores: DataStores,
    clocks: {
        -- os.clock: local durations only.
        clock: () -> number,
        -- os.time: the second local measure of a duration, and display.
        time: () -> number,
    },
    tasks: Tasks,
    server: Server,
    -- Jitter only; seeded in the bench.
    random: { next: () -> number },
    report: {
        warn: (message: string) -> (),
        -- An error caught in a listener, a collector or a resumed thread: a defect of the game or
        -- of the library, never an outcome of the protocol.
        fail: (message: string) -> (),
        -- Counters for the alerts of X3.
        count: (name: string, amount: number) -> (),
    },
    players: PlayersPort?,
    -- Reserved. Version 1 sends and receives no message (P5).
    messaging: unknown?,
}

export type RobloxEngine = {
    -- The DataModel, the `task` library and `Instance`, as a script of the game sees them.
    game: any,
    task: any,
    Instance: any,
    warn: ((message: string) -> ())?,
}

export type RobloxOptions = {
    -- What the game calls the build it runs: the place version when absent.
    build: string?,
    -- Where the counters of requirement X3 go. Nowhere when absent.
    count: ((name: string, amount: number) -> ())?,
}

return nil
