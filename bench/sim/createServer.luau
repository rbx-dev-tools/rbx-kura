-- One simulated game server: its clocks, its request budget, its handles on the services, the
-- globals library code runs with, and what can happen to it (crash, freeze, shutdown).
local DataStoreTypes = require("../fakes/DataStoreTypes")
local SimFormat = require("./SimFormat")
local WorldTypes = require("./WorldTypes")
local createClock = require("./createClock")
local createDataStore = require("../fakes/createDataStore")
local createGlobals = require("../fakes/createGlobals")
local createServerBudget = require("../fakes/createServerBudget")
local luau = require("@lune/luau")

type Parts = WorldTypes.ServerParts

local FRESH: DataStoreTypes.GetOptions = { UseCache = false }

local function createServer(parts: Parts, name: string, options: WorldTypes.ServerOptions?): WorldTypes.Server
    local scheduler, history = parts.scheduler, parts.history
    local clock = createClock(scheduler, if options then options.clock else nil)
    local status: WorldTypes.ServerStatus = "running"
    local players: { [number]: boolean } = {}
    local playerCount = 0
    local closers: { () -> () } = {}
    local restartListeners: { (restartAt: number) -> () } = {}
    local log: { string } = {}
    local stores: { [string]: DataStoreTypes.DataStore } = {}

    local jobId = string.format(
        "%08x-%04x-%04x-%04x-%012x",
        parts.ids.integer(0, 0xFFFFFFFF),
        parts.ids.integer(0, 0xFFFF),
        parts.ids.integer(0, 0xFFFF),
        parts.ids.integer(0, 0xFFFF),
        parts.ids.integer(0, 0xFFFFFFFFFFFF)
    )

    local budget = createServerBudget(scheduler, parts.limits, function(): number
        return playerCount
    end)
    local sent = { count = 0 }
    local context: DataStoreTypes.DataStoreContext = {
        sent = sent,
        refused = function(op: string, store: string, key: string)
            history.record({ kind = "storeRefused", server = name, store = store, key = key, id = op })
        end,
        throttled = function(op: string, store: string, key: string, level: DataStoreTypes.ThrottleLevel)
            history.record({ kind = "throttled", server = name, store = store, key = key, id = op, detail = level })
        end,
        queued = function(op: string, store: string, key: string, seconds: number)
            history.record({ kind = "queued", server = name, store = store, key = key, id = op, amount = seconds })
        end,
        scheduler = scheduler,
        backend = parts.backend,
        faults = parts.faults,
        cache = parts.cache,
        experience = parts.experience,
        budget = budget,
        server = name,
    }

    local function getDataStore(storeName: string): DataStoreTypes.DataStore
        local store = stores[storeName]
        if store == nil then
            store = createDataStore(context, storeName)
            stores[storeName] = store
        end
        return store
    end

    local globals = createGlobals({
        scheduler = scheduler,
        server = name,
        jobId = jobId,
        placeId = 1234567890,
        clock = clock,
        ids = parts.ids,
        log = log,
        dataStoreService = {
            GetDataStore = function(_: any, storeName: string): DataStoreTypes.DataStore
                return getDataStore(storeName)
            end,
        },
        messagingService = parts.messaging.connect(name),
        bindToClose = function(callback: () -> ())
            table.insert(closers, callback)
        end,
    })

    local function shutdown(): (number, boolean)
        local started = scheduler.now()
        history.record({ kind = "shutdownStart", server = name })
        local pending = #closers
        for _, callback in closers do
            scheduler.spawn(name, function()
                callback()
                pending -= 1
            end)
        end
        while pending > 0 and scheduler.now() - started < SimFormat.BIND_TO_CLOSE_SECONDS do
            scheduler.sleep(SimFormat.FRAME_SECONDS)
        end
        local finished = pending == 0
        scheduler.kill(name)
        status = "closed"
        local seconds = scheduler.now() - started
        history.record({
            kind = "shutdownEnd",
            server = name,
            amount = seconds,
            result = if finished then "finished" else "killed",
        })
        return seconds, finished
    end

    return {
        name = name,
        jobId = jobId,
        placeId = 1234567890,
        clock = clock,
        log = log,
        globals = globals,
        status = function(): WorldTypes.ServerStatus
            return status
        end,
        loadModule = function(bytecode: string, moduleName: string): any
            local environment = table.clone(globals)
            environment.script = { Name = moduleName }
            return luau.load(bytecode, { debugName = moduleName, environment = environment, injectGlobals = false })()
        end,
        budget = budget,
        getDataStore = getDataStore,
        getFresh = function(storeName: string, key: string): (unknown, DataStoreTypes.KeyInfo?)
            return getDataStore(storeName):GetAsync(key, FRESH)
        end,
        versions = function(storeName: string, key: string): { DataStoreTypes.VersionInfo }
            return parts.backend.versions(storeName, key)
        end,
        versionAt = function(storeName: string, key: string, atMs: number): unknown
            return parts.backend.versionAt(storeName, key, atMs)
        end,
        requests = function(): number
            return sent.count
        end,
        spawn = function(fn: (...any) -> (), ...: any): thread
            return scheduler.spawn(name, fn, ...)
        end,
        sleep = function(seconds: number): number
            return scheduler.sleep(clock.trueSeconds(seconds))
        end,
        playerCount = function(): number
            return playerCount
        end,
        playerJoined = function(userId: number)
            if not players[userId] then
                players[userId] = true
                playerCount += 1
            end
        end,
        playerLeft = function(userId: number)
            if players[userId] then
                players[userId] = nil
                playerCount -= 1
            end
        end,
        crash = function()
            if status == "running" or status == "frozen" then
                scheduler.kill(name)
                status = "crashed"
                history.record({ kind = "crash", server = name })
            end
        end,
        freeze = function()
            if status == "running" then
                scheduler.freeze(name)
                status = "frozen"
                history.record({ kind = "freeze", server = name })
            end
        end,
        thaw = function()
            if status == "frozen" then
                scheduler.thaw(name)
                status = "running"
                history.record({ kind = "thaw", server = name })
            end
        end,
        jumpClock = function(seconds: number)
            clock.jump(seconds)
            history.record({ kind = "clockJump", server = name, amount = seconds })
        end,
        shutdown = shutdown,
        announceRestart = function(seconds: number)
            history.record({ kind = "restartAnnounced", server = name, amount = seconds })
            local restartAt = SimFormat.EPOCH_SECONDS + scheduler.now() + seconds
            for _, announced in restartListeners do
                scheduler.spawn(name, announced, restartAt)
            end
        end,
        restartScheduled = function(announced: (restartAt: number) -> ())
            table.insert(restartListeners, announced)
        end,
    }
end

return createServer
