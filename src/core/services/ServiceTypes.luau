-- The ports of the core (design 3). The core names no Roblox global but in `findRobloxEngine`
-- (design 3.1): every service comes in through this table, so the same code runs in Roblox, in
-- Lune specs and in the bench (A8).

local LibraryTypes = require("../../libraries/LibraryTypes")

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
    -- Only for the key of a record a deletion fenced first (N8). Absent from a port that cannot
    -- remove: the record then stays fenced.
    RemoveAsync: ((self: DataStore, key: string) -> (unknown, KeyInfo?))?,
}

export type DataStores = {
    get: (name: string) -> DataStore,
    -- GetAsync with UseCache = false: the value the service holds now, not the one this server
    -- cached (design 6.5).
    getFresh: (name: string, key: string) -> (unknown, KeyInfo?),
    -- ListVersionsAsync, oldest first, between two times in milliseconds since the Unix epoch on
    -- the service's clock (0: no bound): the pages of the versions the key keeps, one per UTC
    -- hour (requirements section 0). Absent from a port that keeps no versions (the memory stores
    -- of Studio): the tools on versions then answer `ReadFailed` (X2, design 32.8).
    listVersions: ((name: string, key: string, minMs: number, maxMs: number) -> LibraryTypes.Pages<VersionInfo>)?,
    -- GetVersionAtTimeAsync: the value of the version that was current at a time, in milliseconds
    -- since the Unix epoch, and its key info; nil when the key held nothing then. Absent with
    -- `listVersions`.
    versionAt: ((name: string, key: string, atMs: number) -> (unknown, KeyInfo?))?,
}

-- One item of the pages of `ListVersionsAsync`, a DataStoreObjectVersionInfo, with its names.
export type VersionInfo = {
    Version: string,
    -- Milliseconds since the Unix epoch, on the clock of the data store service.
    CreatedTime: number,
    -- The version a removal left: the key held nothing from then on.
    IsDeleted: boolean,
}

export type Tasks = {
    -- Starts `fn` in a new thread.
    spawn: (fn: () -> ()) -> (),
    -- Runs `fn` after `seconds`; returns its cancel. The cancel also stops a call of `fn` that
    -- already started and yielded (`task.cancel` on its thread): a caller whose `fn` yields
    -- clears its handle first, or never cancels after the start.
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
    -- True under the test world (the memory world of `testing/`, the bench): the development checks
    -- are forced on there, as in Studio (requirement C4). Absent on a real server.
    testWorld: boolean?,
    bindToClose: (callback: () -> ()) -> (),
    -- `game.ServerRestartScheduled` (requirement E8): calls `announced` each time a restart of this
    -- server is announced, with the earliest time it may happen, in seconds since the Unix epoch
    -- (the `UnixTimestamp` of the event's DateTime). Absent where no restart is ever announced.
    restartScheduled: ((announced: (restartAt: number) -> ()) -> ())?,
}

-- Only bindPlayersAsync uses it. Nothing in the core is keyed by a Player.
export type PlayersPort = {
    -- Calls `joined` for each player present and each arrival. `left` registers what to call when
    -- that visit ends. Returns the function that stops observing.
    observe: (joined: (userId: number, left: (onLeft: () -> ()) -> ()) -> ()) -> () -> (),
    kick: (userId: number, message: string) -> (),
    -- `TeleportService.TeleportInitFailed` (requirement E9): calls `failed` with the user id of a
    -- player whose teleport did not start, and the `Enum.TeleportResult` it gave, by name. Every
    -- result but `IsTeleporting` (an earlier teleport of the player is still under way) means the
    -- player stays on this server. Returns the function that stops listening. Absent on a server
    -- that teleports nobody.
    teleportFailed: ((failed: (userId: number, result: TeleportResult) -> ()) -> () -> ())?,
}

-- The items of `Enum.TeleportResult`, by name (read 2026-12-01 in the engine reference).
export type TeleportResult =
    "Success"
    | "Failure"
    | "GameNotFound"
    | "GameEnded"
    | "GameFull"
    | "Unauthorized"
    | "Flooded"
    | "IsTeleporting"

-- How much a log event matters (requirement X7). `debug` is off unless the game switches it on.
export type LogLevel = "debug" | "info" | "warn" | "error"

-- The step of the protocol an event tells of (X7): a load that took the record (`acquire`), took
-- it from a holder that stopped (`takeover`) or asked for it (`releaseRequest`, sent or received),
-- a periodic save (`renew`), a save asked for (`save`), the save that released (`release`), the
-- answer of `canMoveValue` changing (`canMoveValue`, outcome "Yes" or "No"), a transfer of a
-- module (`transfer`), a phase of a transaction (`transaction`), the storage an instance chose at
-- its start (`storage`, at the level `info`, A18).
export type LogStep =
    "acquire"
    | "takeover"
    | "releaseRequest"
    | "renew"
    | "save"
    | "release"
    | "canMoveValue"
    | "transfer"
    | "transaction"
    | "storage"
    -- A value of a `beforeSave` collector refused: the slice kept as it was (A27).
    | "collect"
    -- A load cleared its record under `freshOnJoin` (A34).
    | "fresh"
    -- A plain update or a collected value lowered an amount, applied in production (A3).
    | "lowered"
    -- A slot or member record whose creation or deletion a load of the profile finished (N8).
    | "repair"

-- What a step adds to the fields of its session (X7).
export type LogFields = {
    -- What came of the step, as the step names it: a save outcome, the reason a load stopped, or the
    -- step's own word ("Sent", "Yes", "Credited"). Text for the reader of a log, which no code
    -- matches on: these values belong to unions defined with the API (`SaveOutcome`, `Reason`),
    -- which this file cannot import without a cycle.
    outcome: string?,
    operation: string?,
    -- The other record of a transfer.
    counterpart: string?,
    -- The id of the transaction a `transaction` step is a phase of.
    transaction: string?,
    -- Named durations in seconds: the call, the whole load.
    durations: { [string]: number }?,
}

-- One structured event: a level, the step, the fields, and the message built from them, one line.
export type LogEvent = {
    level: LogLevel,
    step: LogStep,
    message: string,
    record: string?,
    user: (number | string)?,
    session: string?,
    epoch: number?,
    outcome: string?,
    operation: string?,
    counterpart: string?,
    transaction: string?,
    durations: { [string]: number }?,
}

-- The request types whose budget the core reads: the two a committing UpdateAsync draws on, and
-- the one a read draws on (requirements section 0, `callCosts`).
export type RequestType = "GetAsync" | "SetIncrementAsync" | "UpdateAsync"

-- What a server can read of the request budget (requirement E3).
export type BudgetPort = {
    -- DataStoreService:GetRequestBudgetForRequestType: the requests of that type this server may
    -- still send now.
    available: (requestType: RequestType) -> number,
    -- The players connected to this server: each brings the experience 20 writes and 40 reads a
    -- minute, and the server 40 requests of each type.
    players: () -> number,
}

-- The writes the library sent from one server over the last window, by the second they left in,
-- and until when a throttle code holds back the writes that can wait (E3). Kept in the services,
-- so every instance made over the same services counts against one allowance: the allowance is
-- the server's, not an instance's. `createBudget` makes it on first use.
export type WriteWindow = { sent: { [number]: number }, pausedUntil: number }

-- Where the records of an instance live (A18, design 29.2): Roblox's data stores; memory stores,
-- which last as long as the server; or the records of Roblox's data stores read once each and
-- never written, whose changes last in memory as long as the server (`readOnly`, design 35.3).
export type StorageChoice = "roblox" | "memory" | "readOnly"

-- What `store.storage()` answers: the choice, or `probing` while the one read of the probe in
-- Studio has not answered yet (the instants after the instance is made).
export type StorageState = "probing" | StorageChoice

-- The data store port of an instance, over the storage it chose once (`createStoragePort`).
export type StoragePort = {
    dataStores: DataStores,
    state: () -> StorageState,
}

-- HttpService, as much of it as the core uses.
export type Json = {
    encode: (value: unknown) -> string,
}

-- The `Enum.TextFilterContext` a text is filtered with, by name (requirement E11).
export type FilterContext = "PublicChat" | "PrivateChat"

-- What `TextService:FilterStringAsync` returns, as the player text module uses it. Both calls
-- yield, and raise when the service fails.
export type FilteredText = {
    -- `GetNonChatStringForBroadcastAsync`: the text as every player may see it.
    broadcast: () -> string,
    -- `GetNonChatStringForUserAsync`: the text as that viewer may see it.
    forUser: (viewer: number) -> string,
}

-- TextService, as the player text module uses it: `FilterStringAsync(text, author, context)`.
-- Yields, and raises when the service fails or refuses the author.
export type TextFilter = {
    filter: (text: string, author: number, context: FilterContext) -> FilteredText,
}

-- AnalyticsService, as the default sink of the audit uses it: logs an economy event for a player
-- of this server, and nothing for one who left (`Enum.AnalyticsEconomyFlowType[flow]`).
export type Analytics = {
    logEconomyEvent: (
        userId: number,
        flow: "Source" | "Sink",
        currency: string,
        amount: number,
        endingBalance: number,
        transactionType: string,
        itemSku: string?
    ) -> (),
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
    -- Shared by the instances of the server (`createBudget`); nil until the first one is made.
    writes: WriteWindow?,
    -- The memory stores of the server once an instance chose them (A18), shared by every instance
    -- made over these services, as `writes` is: one server never keeps two copies of a record.
    memoryStores: DataStores?,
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
        -- Structured events (X7): every step of the protocol at `debug` while the game has it on.
        -- The Roblox sink prints one line per event with the `[kura]` prefix; a game may route
        -- them to its own logger. Nothing is logged when absent. Each event is handed over in a thread
        -- of its own (`tasks.spawn`), so the sink may yield and never holds the step it tells of.
        log: ((event: LogEvent) -> ())?,
    },
    -- HttpService:JSONEncode: the size of a value is the length of this text (measureBytes), so
    -- the size the library checks is the size Roblox computes. When absent (a memory world), the
    -- size is estimated instead.
    json: Json?,
    players: PlayersPort?,
    -- The request budget (E3). When absent (a memory world), nothing is read and no write waits
    -- for a budget.
    budget: BudgetPort?,
    -- TextService and AnalyticsService (E11, A4): what `createPlayerText` filters with and what
    -- the sink of `createAnalyticsSink` logs to, when the game gives none. When absent (a memory
    -- world), those modules need one given.
    text: TextFilter?,
    analytics: Analytics?,
    -- Reserved. Version 1 sends and receives no message (P5).
    messaging: unknown?,
}

export type RobloxEngine = {
    -- The DataModel, the `task` library and `Instance`, as a script of the game sees them
    -- (`findRobloxEngine` reads them from the globals).
    game: any,
    task: any,
    Instance: any,
    -- The `Enum` global, for the request types of the budget (E3). Without it the services have
    -- no budget port, and the library holds no write back.
    Enum: any?,
    warn: ((message: string) -> ())?,
}

export type RobloxOptions = {
    -- The engine the services run over: the globals of the script (`findRobloxEngine`) when
    -- absent. A spec hands a fake one.
    engine: RobloxEngine?,
    -- What the game calls the build it runs: the place version when absent.
    build: string?,
    -- Where the counters of requirement X3 go. Nowhere when absent.
    count: ((name: string, amount: number) -> ())?,
    -- Where the errors the library catches go (`report.fail`): a listener, a collector or a
    -- resumed thread that raised, with its stack. The engine's `warn` when absent.
    fail: ((message: string) -> ())?,
    -- Where the structured events of X7 go (`report.log`), each in a thread of its own. One line
    -- each through `print` or `warn` when absent.
    log: ((event: LogEvent) -> ())?,
}

return nil
