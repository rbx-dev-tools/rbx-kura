-- The ports of the core (`src/core/services/ServiceTypes.luau`) over one simulated server: its
-- data stores, its clocks, its threads, its job id and its BindToClose. It adds no behaviour.
--
-- One port has no direct counterpart in the bench: `random`, for jitter. The adapter is not given
-- the world's seeded sources, so the draws come from a small generator seeded by the job id, which
-- the seed of the run decides.
local LibraryTypes = require("../../src/libraries/LibraryTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local WorldTypes = require("../sim/WorldTypes")
local deepCopy = require("../../src/libraries/deepCopy")
local encodeRobloxJson = require("../fakes/encodeRobloxJson")
local resumeThread = require("../../src/libraries/resumeThread")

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
            RemoveAsync = function(_, key: string): (unknown, ServiceTypes.KeyInfo?)
                return store:RemoveAsync(key)
            end,
        }
        stores[name] = port
        return port
    end

    local function getFresh(name: string, key: string): (unknown, ServiceTypes.KeyInfo?)
        -- GetAsync with `UseCache = false`, which the fake models (design 12, point 3).
        return server.getFresh(name, key)
    end

    -- A defect of the game or of the library, not an outcome: it becomes a thread that threw, which
    -- the checker reports.
    local function fail(message: string)
        server.spawn(function()
            error(message, 0)
        end)
    end

    return {
        dataStores = {
            get = get,
            getFresh = getFresh,
            -- ListVersionsAsync over the same versions, on one page. A removal leaves no deleted
            -- version in the fake: the versions of a removed key are those it kept before.
            listVersions = function(
                name: string,
                key: string,
                minMs: number,
                maxMs: number
            ): LibraryTypes.Pages<ServiceTypes.VersionInfo>
                local page: { ServiceTypes.VersionInfo } = {}
                for _, version in server.versions(name, key) do
                    local at = version.createdMs
                    if (minMs == 0 or at >= minMs) and (maxMs == 0 or at <= maxMs) then
                        table.insert(page, { Version = version.version, CreatedTime = at, IsDeleted = false })
                    end
                end
                local pages: LibraryTypes.Pages<ServiceTypes.VersionInfo> = {
                    IsFinished = true,
                    GetCurrentPage = function(_): { ServiceTypes.VersionInfo }
                        return page
                    end,
                    AdvanceToNextPageAsync = function(_) end,
                }
                return pages
            end,
            -- GetVersionAtTimeAsync over the versions the fake keeps (X2): the value of the newest one
            -- made at `atMs` or before. Not counted against a budget, as a tool's call is not.
            versionAt = function(name: string, key: string, atMs: number): (unknown, ServiceTypes.KeyInfo?)
                local current: unknown = nil
                for _, version in server.versions(name, key) do
                    if version.createdMs <= atMs then
                        current = version.value
                    end
                end
                return deepCopy(current), nil
            end,
        },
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
            restartScheduled = server.restartScheduled,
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
            fail = fail,
            count = function(name: string, amount: number)
                table.insert(server.log, `count: {name} {amount}`)
            end,
        },
        json = { encode = encodeRobloxJson },
        -- The budgets of the simulated server, as GetRequestBudgetForRequestType reports them.
        budget = {
            available = function(requestType: ServiceTypes.RequestType): number
                return server.budget.available(requestType)
            end,
            players = server.playerCount,
        },
    }
end

return createBenchServices
