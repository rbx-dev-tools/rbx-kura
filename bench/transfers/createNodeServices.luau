-- The ports of the core (design 3) over one simulated server of a transfer scenario: its data
-- stores, its clocks, its threads, its BindToClose, and what it reports, kept for the checks.
-- The read without cache goes to the backend behind the same latency and the same
-- injected errors as a `GetAsync`; this branch of the bench has no such read behind its port yet.
local DataStoreFormat = require("../fakes/DataStoreFormat")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local SimFormat = require("../sim/SimFormat")
local WorldTypes = require("../sim/WorldTypes")
local createPrng = require("../sim/createPrng")
local encodeRobloxJson = require("../fakes/encodeRobloxJson")
local resumeThread = require("../../src/libraries/resumeThread")

-- A stream of its own, away from those of the simulation.
local STREAM_NODE = 31

-- The write window of each simulated server, shared by its instances (`budget`). Weak keys, so a
-- world that ends takes its windows with it.
local windows: { [WorldTypes.Server]: ServiceTypes.WriteWindow } = {}
setmetatable(windows, { __mode = "k" })

local function createNodeServices(
    server: WorldTypes.Server,
    world: WorldTypes.World,
    counters: { [string]: number },
    warnings: { string },
    budget: boolean?
): ServiceTypes.Services
    local scheduler = world.scheduler
    local random = createPrng(world.seed, STREAM_NODE + #world.servers)

    local function get(name: string): ServiceTypes.DataStore
        local store = server.getDataStore(name)
        return {
            UpdateAsync = function(
                _: ServiceTypes.DataStore,
                key: string,
                transform: ServiceTypes.Transform
            ): (unknown, ServiceTypes.KeyInfo?)
                return store:UpdateAsync(key, transform)
            end,
            SetAsync = function(_: ServiceTypes.DataStore, key: string, value: unknown): string
                return store:SetAsync(key, value)
            end,
            RemoveAsync = function(_: ServiceTypes.DataStore, key: string): (unknown, ServiceTypes.KeyInfo?)
                return store:RemoveAsync(key)
            end,
        }
    end

    local function getFresh(name: string, key: string): (unknown, ServiceTypes.KeyInfo?)
        local half = world.faults.sampleLatency() / 2
        scheduler.sleep(half, SimFormat.SERVICE_OWNER)
        local fault = world.faults.match("error", "GetAsync", server.name, name, key)
        if fault ~= nil then
            scheduler.sleep(half, server.name)
            error(fault.message or DataStoreFormat.ERROR_SERVICE, 0)
        end
        local value, info = world.backend.read(name, key)
        scheduler.sleep(half, server.name)
        return value, info
    end

    local function delay(seconds: number, fn: () -> ()): () -> ()
        local cancelled = false
        server.spawn(function()
            server.sleep(seconds)
            if not cancelled then
                fn()
            end
        end)
        return function()
            cancelled = true
        end
    end

    -- A defect of the game or of the library, not an outcome: it becomes a thread that threw, which
    -- the checker reports.
    local function fail(message: string)
        server.spawn(function()
            error(message, 0)
        end)
    end

    local services: ServiceTypes.Services = {
        dataStores = { get = get, getFresh = getFresh },
        clocks = { clock = server.clock.clock, time = server.clock.time },
        tasks = {
            spawn = function(fn: () -> ())
                server.spawn(fn)
            end,
            delay = delay,
            wait = server.sleep,
            resume = function(waiter: thread, arrived: boolean)
                resumeThread(waiter, arrived, fail)
            end,
        },
        server = {
            jobId = server.jobId,
            placeId = server.placeId,
            build = "bench",
            isStudio = false,
            testWorld = true,
            bindToClose = function(callback: () -> ())
                -- The globals of a simulated server are `any`: this is its `game:BindToClose`.
                server.globals.game:BindToClose(callback)
            end,
        },
        random = { next = random.next },
        report = {
            fail = fail,
            warn = function(message: string)
                table.insert(warnings, message)
            end,
            count = function(name: string, amount: number)
                counters[name] = (counters[name] or 0) + amount
            end,
        },
        json = { encode = encodeRobloxJson },
    }
    if budget then
        -- The budgets of the simulated server, as GetRequestBudgetForRequestType reports them, and
        -- one write window for every instance of the server, as `serverShareOf` gives on Roblox.
        services.budget = {
            available = function(requestType: ServiceTypes.RequestType): number
                return server.budget.available(requestType)
            end,
            players = server.playerCount,
        }
        local window: ServiceTypes.WriteWindow? = windows[server]
        if window == nil then
            local fresh: ServiceTypes.WriteWindow = { sent = {}, pausedUntil = 0 }
            windows[server] = fresh
            window = fresh
        end
        services.writes = window
    end
    return services
end

return createNodeServices
