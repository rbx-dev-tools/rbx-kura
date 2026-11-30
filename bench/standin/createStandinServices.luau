-- The ports of the core (design 3) over one simulated server: its data stores, its clocks, its
-- threads. The read without cache goes to the backend behind the same latency and the same
-- injected errors as a `GetAsync`; this branch of the bench has no such read behind its port yet.
local DataStoreFormat = require("../fakes/DataStoreFormat")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local SimFormat = require("../sim/SimFormat")
local WorldTypes = require("../sim/WorldTypes")
local createPrng = require("../sim/createPrng")
local encodeRobloxJson = require("../fakes/encodeRobloxJson")

-- A stream of its own, away from those of the simulation.
local STREAM_STANDIN = 31

local function createStandinServices(
    server: WorldTypes.Server,
    world: WorldTypes.World,
    counters: { [string]: number },
    warnings: { string }
): ServiceTypes.Services
    local scheduler = world.scheduler
    local random = createPrng(world.seed, STREAM_STANDIN + #world.servers)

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

    return {
        dataStores = { get = get, getFresh = getFresh },
        clocks = { clock = server.clock.clock, time = server.clock.time },
        tasks = {
            spawn = function(fn: () -> ())
                server.spawn(fn)
            end,
            delay = delay,
            wait = server.sleep,
        },
        server = {
            jobId = server.jobId,
            placeId = server.placeId,
            build = "standin",
            isStudio = false,
            bindToClose = function(_: () -> ()) end,
        },
        random = { next = random.next },
        report = {
            -- A defect of the game or of the library: it fails the run, as a thread that threw.
            fail = function(message: string)
                server.spawn(function()
                    error(message, 0)
                end)
            end,
            warn = function(message: string)
                table.insert(warnings, message)
            end,
            count = function(name: string, amount: number)
                counters[name] = (counters[name] or 0) + amount
            end,
        },
        json = { encode = encodeRobloxJson },
    }
end

return createStandinServices
