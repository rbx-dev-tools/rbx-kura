-- One simulated experience for one seed: the scheduler, the shared services, the servers and the
-- recorded history. Everything random in a run comes from the seed given here.
local DataStoreFormat = require("../fakes/DataStoreFormat")
local DataStoreTypes = require("../fakes/DataStoreTypes")
local SimFormat = require("./SimFormat")
local WorldTypes = require("./WorldTypes")
local createBackend = require("../fakes/createBackend")
local createCacheControl = require("../fakes/createCacheControl")
local createExperienceBudget = require("../fakes/createExperienceBudget")
local createFaults = require("../fakes/createFaults")
local createHistory = require("./createHistory")
local createMessagingBus = require("../fakes/createMessagingBus")
local createPrng = require("./createPrng")
local createScheduler = require("./createScheduler")
local createServer = require("./createServer")

local function createWorld(seed: number, options: WorldTypes.WorldOptions?): WorldTypes.World
    local scheduler = createScheduler(createPrng(seed, SimFormat.STREAM_SCHEDULER))
    local history = createHistory(scheduler)
    local limits: DataStoreTypes.Limits = if options and options.limits then options.limits else DataStoreFormat.LIMITS
    local servers: { WorldTypes.Server } = {}
    local idCount = 0

    local function playerCount(): number
        local total = 0
        for _, server in servers do
            local status = server.status()
            if status == "running" or status == "frozen" then
                total += server.playerCount()
            end
        end
        return total
    end

    local observers: { (commit: DataStoreTypes.Commit) -> () } = {}
    local backend = createBackend(scheduler, limits, function(commit: DataStoreTypes.Commit)
        history.record({
            kind = "commit",
            server = commit.writer,
            store = commit.store,
            key = commit.key,
            detail = commit.op,
            value = commit.value,
            calledAt = commit.calledAt,
        })
        for _, observer in table.clone(observers) do
            observer(commit)
        end
    end)
    local faults = createFaults(
        createPrng(seed, SimFormat.STREAM_FAULTS),
        createPrng(seed, SimFormat.STREAM_LATENCY),
        function(kind, op, server, store, key)
            if kind ~= "delay" then
                history.record({ kind = "fault", server = server, store = store, key = key, id = op, detail = kind })
            end
        end
    )
    local cache = createCacheControl(createPrng(seed, SimFormat.STREAM_CACHE))
    local messaging = createMessagingBus(scheduler, createPrng(seed, SimFormat.STREAM_MESSAGING), history)
    local parts: WorldTypes.ServerParts = {
        scheduler = scheduler,
        history = history,
        backend = backend,
        faults = faults,
        cache = cache,
        experience = createExperienceBudget(scheduler, limits, playerCount),
        messaging = messaging,
        limits = limits,
        ids = createPrng(seed, SimFormat.STREAM_IDS),
    }

    return {
        seed = seed,
        scheduler = scheduler,
        history = history,
        backend = backend,
        faults = faults,
        cache = cache,
        messaging = messaging,
        scenarioRandom = if options and options.scenarioRandom
            then options.scenarioRandom
            else createPrng(seed, SimFormat.STREAM_SCENARIO),
        gameRandom = createPrng(seed, SimFormat.STREAM_GAME),
        servers = servers,
        addServer = function(name: string, serverOptions: WorldTypes.ServerOptions?): WorldTypes.Server
            local server = createServer(parts, name, serverOptions)
            table.insert(servers, server)
            history.record({ kind = "serverStart", server = name, id = server.jobId })
            return server
        end,
        findServer = function(name: string): WorldTypes.Server?
            for _, server in servers do
                if server.name == name then
                    return server
                end
            end
            return nil
        end,
        sleep = function(seconds: number)
            scheduler.sleep(seconds)
        end,
        nextId = function(prefix: string): string
            idCount += 1
            return `{prefix}{idCount}`
        end,
        watchCommits = function(observer: (commit: DataStoreTypes.Commit) -> ()): () -> ()
            table.insert(observers, observer)
            return function()
                local index = table.find(observers, observer)
                if index then
                    table.remove(observers, index)
                end
            end
        end,
        playerCount = playerCount,
    }
end

return createWorld
