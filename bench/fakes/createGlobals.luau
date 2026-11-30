-- The globals one simulated server gives the Roblox code it runs: `game`, `workspace`, `task`, `os`,
-- `Instance`, `Enum`, `DateTime`, `warn`, `print`, and the services behind `game:GetService`.
-- This is how an unmodified library runs in the bench. Each server loads its own copy of a module
-- into its own globals, so module state is per server, as it is in Roblox.
--
-- Every value here is read by untyped third-party code, so the tables are `any` at this boundary.
local SimFormat = require("../sim/SimFormat")
local SimTypes = require("../sim/SimTypes")
local WorldTypes = require("../sim/WorldTypes")
local createHttpService = require("./createHttpService")
local createRunService = require("./createRunService")
local createSignal = require("./createSignal")
local createTaskLibrary = require("./createTaskLibrary")

export type Parts = {
    scheduler: SimTypes.Scheduler,
    server: string,
    jobId: string,
    placeId: number,
    clock: SimTypes.Clock,
    ids: SimTypes.Prng,
    log: { string },
    dataStoreService: { [string]: any },
    messagingService: WorldTypes.MessagingService,
    bindToClose: (callback: () -> ()) -> (),
}

local function line(...: any): string
    local words: { string } = {}
    for index = 1, select("#", ...) do
        words[index] = tostring((select(index, ...)))
    end
    return table.concat(words, " ")
end

local function createGlobals(parts: Parts): ({ [string]: any }, { [string]: any })
    local scheduler, clock = parts.scheduler, parts.clock
    local task = createTaskLibrary(scheduler, parts.server, clock)
    local players = {
        PlayerAdded = createSignal(task.spawn),
        PlayerRemoving = createSignal(task.spawn),
        list = {},
    }
    function players.GetPlayers(): { any }
        return table.clone(players.list)
    end

    local services: { [string]: any } = {
        DataStoreService = parts.dataStoreService,
        MessagingService = parts.messagingService,
        HttpService = createHttpService(parts.ids),
        RunService = createRunService(scheduler, parts.server, clock, task.spawn),
        Players = players,
    }

    -- The functions of `os`, with the two clocks replaced by the server's own.
    local osLibrary: { [string]: any } = {
        date = os.date,
        difftime = os.difftime,
        clock = function(): number
            return clock.clock()
        end,
        time = function(when: any): number
            return if when == nil then clock.time() else os.time(when)
        end,
    }

    local game: { [string]: any } = {
        PlaceId = parts.placeId,
        JobId = parts.jobId,
        GetService = function(_: any, name: string): any
            return services[name] or error(`the bench has no fake for the service {name}`, 2)
        end,
        BindToClose = function(_: any, callback: () -> ())
            parts.bindToClose(callback)
        end,
    }
    for name, service in services do
        game[name] = service
    end

    local globals: { [string]: any } = {
        game = game,
        task = task,
        os = osLibrary,
        workspace = {
            -- The time every server of the experience agrees on, not the server's own clock.
            GetServerTimeNow = function(): number
                return SimFormat.EPOCH_SECONDS + scheduler.now()
            end,
        },
        Instance = {
            new = function(className: string): any
                if className == "DataStoreOptions" then
                    return { SetExperimentalFeatures = function() end }
                elseif className == "DataStoreGetOptions" then
                    return { UseCache = true }
                end
                return error(`the bench has no fake for Instance.new("{className}")`, 2)
            end,
        },
        Enum = {
            SortDirection = { Ascending = "Ascending", Descending = "Descending" },
        },
        DateTime = {
            now = function(): any
                local millis = math.floor((clock.time() + scheduler.now() % 1) * 1000)
                return { UnixTimestampMillis = millis, UnixTimestamp = millis // 1000 }
            end,
        },
        tick = function(): number
            return clock.time() + scheduler.now() % 1
        end,
        time = function(): number
            return clock.clock()
        end,
        wait = task.wait,
        spawn = task.defer,
        delay = task.delay,
        warn = function(...: any)
            table.insert(parts.log, "warn: " .. line(...))
        end,
        print = function(...: any)
            table.insert(parts.log, line(...))
        end,
        require = function(target: any): any
            return error(`the bench cannot require {tostring(target)}`, 2)
        end,
    }
    -- The standard library is handed over by name, so nothing of the host runtime (its `require`, its
    -- real clocks, its own `task`) leaks into the simulated server.
    for libraryName, library in
        {
            math = math,
            string = string,
            table = table,
            coroutine = coroutine,
            bit32 = bit32,
            utf8 = utf8,
            buffer = buffer,
            debug = debug,
            pairs = pairs,
            ipairs = ipairs,
            next = next,
            type = type,
            typeof = typeof,
            tostring = tostring,
            tonumber = tonumber,
            select = select,
            pcall = pcall,
            xpcall = xpcall,
            error = error,
            assert = assert,
            unpack = unpack,
            setmetatable = setmetatable,
            getmetatable = getmetatable,
            rawget = rawget,
            rawset = rawset,
            rawequal = rawequal,
            rawlen = rawlen,
            newproxy = newproxy,
        } :: { [string]: any } -- a list of unrelated library types has no common type but `any`
    do
        globals[libraryName] = library
    end
    return globals, players
end

return createGlobals
