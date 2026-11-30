-- The ports of the core (`src/core/services/ServiceTypes.luau`) over one simulated server: its
-- data stores, its clocks, its threads, its job id and its BindToClose. It adds no behaviour.
--
-- Two ports have no direct counterpart in the bench yet:
--
-- * `getFresh`, the read without the cache. The fake has no such read (design 12, point 3). A
--   read served from the cache takes no time in the fake, and a read of the service takes its
--   latency: this port reads again until the answer took time. The value is then the one the
--   service held, as `GetAsync` with `UseCache = false` gives on the real service, but it can
--   arrive up to the lifetime of the cached value later.
-- * `random`, for jitter. The adapter is not given the world's seeded sources, so the draws come
--   from a small generator seeded by the job id, which the seed of the run decides.
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local WorldTypes = require("../sim/WorldTypes")
local encodeRobloxJson = require("../fakes/encodeRobloxJson")

-- Between two tries of a fresh read that the cache answered.
local FRESH_RETRY_SECONDS = 0.1

local function createBenchServices(server: WorldTypes.Server): ServiceTypes.Services
    local stores: { [string]: ServiceTypes.DataStore } = {}
    local state = 1
    for index = 1, #server.jobId do
        state = (state * 31 + string.byte(server.jobId, index)) % 2147483648
    end

    local function get(name: string): ServiceTypes.DataStore
        local known = stores[name]
        if known ~= nil then
            return known
        end
        local store = server.getDataStore(name)
        local port: ServiceTypes.DataStore = {
            UpdateAsync = function(_, key: string, transform: ServiceTypes.Transform)
                return store:UpdateAsync(key, transform)
            end,
            SetAsync = function(_, key: string, value: unknown): string
                return store:SetAsync(key, value)
            end,
        }
        stores[name] = port
        return port
    end

    local function getFresh(name: string, key: string): (unknown, ServiceTypes.KeyInfo?)
        local store = server.getDataStore(name)
        while true do
            local before = server.clock.clock()
            local value, info = store:GetAsync(key)
            if server.clock.clock() > before then
                return value, info
            end
            server.sleep(FRESH_RETRY_SECONDS)
        end
    end

    return {
        dataStores = { get = get, getFresh = getFresh },
        clocks = { clock = server.clock.clock, time = server.clock.time },
        tasks = {
            spawn = function(fn: () -> ())
                server.spawn(fn)
            end,
            delay = function(seconds: number, fn: () -> ()): () -> ()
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
            end,
            wait = server.sleep,
        },
        server = {
            jobId = server.jobId,
            placeId = server.placeId,
            build = "bench",
            isStudio = false,
            bindToClose = function(callback: () -> ())
                -- The globals of a simulated server are `any`: this is its `game:BindToClose`.
                server.globals.game:BindToClose(callback)
            end,
        },
        random = {
            next = function(): number
                state = (state * 1103515245 + 12345) % 2147483648
                return state / 2147483648
            end,
        },
        report = {
            warn = function(message: string)
                table.insert(server.log, "warn: " .. message)
            end,
            fail = function(message: string)
                -- A defect, not an outcome: it becomes a thread that threw, which the checker reports.
                server.spawn(function()
                    error(message, 0)
                end)
            end,
            count = function(name: string, amount: number)
                table.insert(server.log, `count: {name} {amount}`)
            end,
        },
        json = { encode = encodeRobloxJson },
    }
end

return createBenchServices
