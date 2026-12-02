-- The ports of the core over the real engine (design 3). `createPlayerData` with no `services`
-- builds them over the engine of the script (`findRobloxEngine`); a game calls this itself only to
-- hand over its sinks:
--
--   local services = createRobloxServices({ log = sendToMyLogger })
--
-- A spec hands a fake engine in `options.engine`. The engine is `any` here, for one reason: this
-- repository is analysed on the standard platform, which knows no Roblox type, and the library
-- must load in Lune. Every value read from the engine below is therefore unchecked by the
-- analysis; the spec next to this file runs it on a fake engine. On Roblox it carries the core
-- suite on real servers (docs/bench.md, "The core on real servers"): three real servers with
-- real job ids, every call of the core going through these ports.
local LibraryTypes = require("../../libraries/LibraryTypes")
local ServiceFormat = require("./ServiceFormat")
local ServiceTypes = require("./ServiceTypes")
local cancelThread = require("../../libraries/cancelThread")
local createRobloxAnalytics = require("./createRobloxAnalytics")
local createRobloxTextFilter = require("./createRobloxTextFilter")
local exhaustiveMatch = require("../../libraries/exhaustiveMatch")
local findRobloxEngine = require("./findRobloxEngine")
local readTeleportResult = require("./readTeleportResult")

type Engine = ServiceTypes.RobloxEngine

type Options = ServiceTypes.RobloxOptions

local function createRobloxServices(options: Options?): ServiceTypes.Services
    local found: Engine? = if options and options.engine then options.engine else findRobloxEngine()
    if found == nil then
        error(ServiceFormat.NO_ENGINE, 0)
    end
    local engine: Engine = found
    local game, task = engine.game, engine.task
    local dataStoreService = game:GetService("DataStoreService")
    local playersService = game:GetService("Players")
    local teleportService = game:GetService("TeleportService")
    local httpService = game:GetService("HttpService")
    local warn: (message: string) -> () = engine.warn or print
    local count = if options then options.count else nil
    -- The game's own sinks (X3): its logger gets the errors and the events instead of the output.
    local fail = if options then options.fail else nil
    local log = if options then options.log else nil

    -- GetAsync with UseCache = false: the value the service holds, not the one this server cached.
    local uncached = engine.Instance.new("DataStoreGetOptions")
    uncached.UseCache = false

    local stores: { [string]: ServiceTypes.DataStore } = {}
    local function get(name: string): ServiceTypes.DataStore
        local known = stores[name]
        if known ~= nil then
            return known
        end
        local store = dataStoreService:GetDataStore(name)
        local port: ServiceTypes.DataStore = {
            UpdateAsync = function(_, key: string, transform: ServiceTypes.Transform): (unknown, ServiceTypes.KeyInfo?)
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

    local jobId: string = game.JobId
    if jobId == "" then
        -- Studio has no job id: one is made up, so two Studio sessions never share a session id.
        jobId = "studio-" .. httpService:GenerateGUID(false)
    end
    local build: string? = if options then options.build else nil

    local players: ServiceTypes.PlayersPort = {
        observe = function(joined: (userId: number, left: (onLeft: () -> ()) -> ()) -> ()): () -> ()
            -- One visit per Player object. Nothing is kept by Player: the departure of a visit is
            -- recognised by comparing the object that leaves with the one that arrived.
            local function arrived(player: any)
                local callbacks: { () -> () } = {}
                local connection: any = nil
                connection = playersService.PlayerRemoving:Connect(function(removed: any)
                    if removed == player then
                        connection:Disconnect()
                        for _, callback in callbacks do
                            task.spawn(callback)
                        end
                    end
                end)
                joined(player.UserId, function(onLeft: () -> ())
                    table.insert(callbacks, onLeft)
                end)
            end
            local added = playersService.PlayerAdded:Connect(arrived)
            for _, player in playersService:GetPlayers() do
                task.spawn(arrived, player)
            end
            return function()
                added:Disconnect()
            end
        end,
        kick = function(userId: number, message: string)
            local player = playersService:GetPlayerByUserId(userId)
            if player ~= nil then
                player:Kick(message)
            end
        end,
        teleportFailed = function(failed: (userId: number, result: ServiceTypes.TeleportResult) -> ()): () -> ()
            local connection = teleportService.TeleportInitFailed:Connect(function(player: any, result: any)
                failed(player.UserId, readTeleportResult(if result ~= nil then result.Name else nil))
            end)
            return function()
                connection:Disconnect()
            end
        end,
    }

    -- TextService and AnalyticsService (E11, A4), reached at the first call: a server that runs
    -- neither module never asks for them.
    local enums = engine.Enum
    local text: ServiceTypes.TextFilter? = if enums ~= nil
        then {
            filter = function(
                written: string,
                author: number,
                context: ServiceTypes.FilterContext
            ): ServiceTypes.FilteredText
                local service = game:GetService("TextService")
                return createRobloxTextFilter(service, enums.TextFilterContext).filter(written, author, context)
            end,
        }
        else nil
    local analytics: ServiceTypes.Analytics? = if enums ~= nil
        then {
            logEconomyEvent = function(
                userId: number,
                flow: "Source" | "Sink",
                currency: string,
                amount: number,
                endingBalance: number,
                transactionType: string,
                itemSku: string?
            )
                createRobloxAnalytics(
                    game:GetService("AnalyticsService"),
                    playersService,
                    enums.AnalyticsEconomyFlowType
                ).logEconomyEvent(
                    userId,
                    flow,
                    currency,
                    amount,
                    endingBalance,
                    transactionType,
                    itemSku
                )
            end,
        }
        else nil

    -- The budget of each request type, read from the engine at every call (E3).
    local requestTypes = if engine.Enum ~= nil then engine.Enum.DataStoreRequestType else nil
    local budget: ServiceTypes.BudgetPort? = if requestTypes ~= nil
        then {
            available = function(requestType: ServiceTypes.RequestType): number
                return dataStoreService:GetRequestBudgetForRequestType(requestTypes[requestType])
            end,
            players = function(): number
                return #playersService:GetPlayers()
            end,
        }
        else nil

    return {
        budget = budget,
        dataStores = {
            get = get,
            getFresh = function(name: string, key: string): (unknown, ServiceTypes.KeyInfo?)
                get(name)
                return dataStoreService:GetDataStore(name):GetAsync(key, uncached)
            end,
            -- Oldest first: Ascending is the engine's default when no Enum was handed over.
            listVersions = function(
                name: string,
                key: string,
                minMs: number,
                maxMs: number
            ): LibraryTypes.Pages<ServiceTypes.VersionInfo>
                local ascending = if engine.Enum ~= nil then engine.Enum.SortDirection.Ascending else nil
                return dataStoreService:GetDataStore(name):ListVersionsAsync(key, ascending, minMs, maxMs)
            end,
            versionAt = function(name: string, key: string, atMs: number): (unknown, ServiceTypes.KeyInfo?)
                return dataStoreService:GetDataStore(name):GetVersionAtTimeAsync(key, atMs)
            end,
        },
        clocks = {
            clock = function(): number
                return os.clock()
            end,
            time = function(): number
                return os.time()
            end,
        },
        tasks = {
            spawn = function(fn: () -> ())
                task.spawn(fn)
            end,
            delay = function(seconds: number, fn: () -> ()): () -> ()
                -- The thread of the timer is cancelled with it, not left waiting until it expires.
                local thread: thread = task.delay(seconds, fn)
                return function()
                    cancelThread(task.cancel, thread)
                end
            end,
            wait = function(seconds: number): number
                return task.wait(seconds)
            end,
            resume = function(waiter: thread, arrived: boolean)
                task.spawn(waiter, arrived)
            end,
        },
        server = {
            jobId = jobId,
            placeId = game.PlaceId,
            build = build or tostring(game.PlaceVersion),
            isStudio = game:GetService("RunService"):IsStudio(),
            bindToClose = function(callback: () -> ())
                game:BindToClose(callback)
            end,
            restartScheduled = function(announced: (restartAt: number) -> ())
                -- The event gives a DateTime: the earliest time of the restart.
                game.ServerRestartScheduled:Connect(function(restartTime: any)
                    announced(restartTime.UnixTimestamp)
                end)
            end,
        },
        random = {
            next = function(): number
                return math.random()
            end,
        },
        report = {
            warn = function(message: string)
                warn("[playerdata] " .. message)
            end,
            fail = function(message: string)
                if fail ~= nil then
                    fail(message)
                    return
                end
                warn("[playerdata] error: " .. message)
            end,
            count = function(name: string, amount: number)
                if count ~= nil then
                    count(name, amount)
                end
            end,
            -- One line per event, which `LogService.MessageOut` sees (X7).
            log = function(event: ServiceTypes.LogEvent)
                if log ~= nil then
                    log(event)
                    return
                end
                local level: ServiceTypes.LogLevel = event.level
                if level == "warn" or level == "error" then
                    warn(event.message)
                elseif level == "debug" or level == "info" then
                    print(event.message)
                else
                    exhaustiveMatch(level)
                end
            end,
        },
        players = players,
        text = text,
        analytics = analytics,
        json = {
            encode = function(value: unknown): string
                return httpService:JSONEncode(value)
            end,
        },
    }
end

return createRobloxServices
