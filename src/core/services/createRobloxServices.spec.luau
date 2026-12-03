-- The ports over the engine, on a fake engine: what each port asks of the engine and what it
-- gives back. It proves the wiring of this file, not the engine: that needs a run in Roblox.
local BudgetFormat = require("../budget/BudgetFormat")
local ServiceTypes = require("./ServiceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createBudget = require("../budget/createBudget")
local createRobloxServices = require("./createRobloxServices")

type Listener = (...unknown) -> ()

local function createEvent()
    local listeners: { Listener } = {}
    return {
        fire = function(...: unknown)
            for _, listener in table.clone(listeners) do
                listener(...)
            end
        end,
        event = {
            Connect = function(_: unknown, listener: Listener)
                table.insert(listeners, listener)
                return {
                    Disconnect = function(_: unknown)
                        local index = table.find(listeners, listener)
                        if index ~= nil then
                            table.remove(listeners, index)
                        end
                    end,
                }
            end,
        },
    }
end

-- A fake of what the port reads: `any` on purpose, as the engine is for this repository.
local function createEngine(jobId: string, isStudio: boolean)
    local calls: { string } = {}
    local timers: { thread } = {}
    local kicked: { string } = {}
    local closers: { () -> () } = {}
    local added, removing = createEvent(), createEvent()
    local teleportFailed, restartScheduled = createEvent(), createEvent()
    local present: { any } = {}
    local store = {
        UpdateAsync = function(_: unknown, key: string, transform: (unknown, unknown) -> unknown): (unknown, unknown)
            table.insert(calls, "UpdateAsync " .. key)
            return transform(41, nil), nil
        end,
        GetAsync = function(_: unknown, key: string, options: any): (unknown, unknown)
            table.insert(calls, `GetAsync {key} UseCache={tostring(options and options.UseCache)}`)
            return 41, nil
        end,
        SetAsync = function(_: unknown, key: string): string
            table.insert(calls, "SetAsync " .. key)
            return "1"
        end,
        ListVersionsAsync = function(_: unknown, key: string, direction: any, minMs: number, maxMs: number)
            local name = if direction ~= nil then direction.Name else "nil"
            table.insert(calls, `ListVersionsAsync {key} {name} {minMs} {maxMs}`)
            return {
                IsFinished = true,
                GetCurrentPage = function(_: unknown)
                    return { { Version = "07", CreatedTime = 1_800_000_000_000, IsDeleted = false } }
                end,
                AdvanceToNextPageAsync = function(_: unknown) end,
            }
        end,
        GetVersionAtTimeAsync = function(_: unknown, key: string, atMs: number): (unknown, unknown)
            table.insert(calls, `GetVersionAtTimeAsync {key} {atMs}`)
            return 40, nil
        end,
    }
    local services: { [string]: any } = {
        DataStoreService = {
            GetDataStore = function(_: unknown, name: string)
                table.insert(calls, "GetDataStore " .. name)
                return store
            end,
            GetRequestBudgetForRequestType = function(_: unknown, requestType: any): number
                table.insert(calls, "GetRequestBudgetForRequestType " .. requestType.Name)
                return 146
            end,
        },
        Players = {
            PlayerAdded = added.event,
            PlayerRemoving = removing.event,
            GetPlayers = function(_: unknown)
                return table.clone(present)
            end,
            GetPlayerByUserId = function(_: unknown, userId: number)
                for _, player in present do
                    if player.UserId == userId then
                        return player
                    end
                end
                return nil
            end,
        },
        TeleportService = { TeleportInitFailed = teleportFailed.event },
        RunService = {
            IsStudio = function(_: unknown): boolean
                return isStudio
            end,
        },
        HttpService = {
            GenerateGUID = function(_: unknown): string
                return "0f8fad5b-d9cb-469f-a165-70867728950e"
            end,
            JSONEncode = function(_: unknown, value: unknown): string
                return `json of {tostring(value)}`
            end,
        },
    }
    local game: any = {
        JobId = jobId,
        PlaceId = 1234567890,
        PlaceVersion = 318,
        ServerRestartScheduled = restartScheduled.event,
        GetService = function(_: unknown, name: string)
            return services[name]
        end,
        BindToClose = function(_: unknown, callback: () -> ())
            table.insert(closers, callback)
        end,
    }
    local task: any = {
        -- A function, or a parked thread to resume with what follows: the two forms of `task.spawn`.
        spawn = function(target: any, ...: unknown)
            if type(target) == "thread" then
                table.insert(calls, "task.spawn thread")
                coroutine.resume(target, ...)
            else
                -- Not a thread, so the function form: the engine is `any` here.
                local run: (...unknown) -> () = target
                run(...)
            end
        end,
        -- A parked thread the spec runs with `expire`, as the engine would after the delay.
        delay = function(_: number, fn: () -> ()): thread
            local thread = coroutine.create(fn)
            table.insert(timers, thread)
            return thread
        end,
        cancel = function(thread: thread)
            table.insert(calls, "task.cancel")
            coroutine.close(thread)
        end,
        wait = function(seconds: number): number
            return seconds
        end,
    }
    local function player(userId: number): any
        return {
            UserId = userId,
            Kick = function(_: unknown, message: string)
                table.insert(kicked, `{userId} {message}`)
            end,
        }
    end
    local engine: ServiceTypes.RobloxEngine = {
        game = game,
        task = task,
        Instance = {
            new = function(className: string): any
                return { ClassName = className, UseCache = true }
            end,
        },
        Enum = {
            DataStoreRequestType = {
                GetAsync = { Name = "GetAsync" },
                SetIncrementAsync = { Name = "SetIncrementAsync" },
                UpdateAsync = { Name = "UpdateAsync" },
            },
            SortDirection = { Ascending = { Name = "Ascending" } },
        },
    }
    return {
        engine = engine,
        calls = calls,
        timers = timers,
        kicked = kicked,
        closers = closers,
        present = present,
        player = player,
        added = added.fire,
        removing = removing.fire,
        teleportFailed = teleportFailed.fire,
        restartScheduled = restartScheduled.fire,
    }
end

return function(spec: SpecTypes.Spec)
    spec.test("the budget port reads the engine's budget of a request type and counts the players", function(expect)
        local fake = createEngine("8f14e45f-ceea-467f-a2b1-6c3d1a9e7b20", false)
        local budget = createRobloxServices({ engine = fake.engine }).budget
        expect.truthy(budget ~= nil, "an engine with its Enum has a budget port")
        if budget ~= nil then
            expect.equal(budget.available("UpdateAsync"), 146)
            expect.equal(fake.calls[#fake.calls], "GetRequestBudgetForRequestType UpdateAsync")
            expect.equal(budget.available("SetIncrementAsync"), 146)
            expect.equal(fake.calls[#fake.calls], "GetRequestBudgetForRequestType SetIncrementAsync")
            expect.equal(budget.players(), 0)
            table.insert(fake.present, fake.player(1234567890))
            expect.equal(budget.players(), 1)
        end
        local bare = table.clone(fake.engine)
        bare.Enum = nil
        expect.equal(createRobloxServices({ engine = bare }).budget, nil, "without the Enum global nothing is read")
    end)

    spec.test("the data store port passes the calls through, and the fresh read skips the cache", function(expect)
        local fake = createEngine("8f14e45f-ceea-467f-a2b1-6c3d1a9e7b20", false)
        local services = createRobloxServices({ engine = fake.engine })
        local store = services.dataStores.get("mygame")
        local value = store:UpdateAsync("u1234567890", function(stored: unknown)
            return if type(stored) == "number" then stored + 1 else nil, nil, nil
        end)
        expect.equal(value, 42)
        expect.equal((services.dataStores.getFresh("mygame", "u1234567890")), 41)
        expect.equal(fake.calls[2], "UpdateAsync u1234567890")
        expect.equal(fake.calls[#fake.calls], "GetAsync u1234567890 UseCache=false")
    end)

    spec.test("the version calls list a key's versions oldest first and read one at a time", function(expect)
        local fake = createEngine("8f14e45f-ceea-467f-a2b1-6c3d1a9e7b20", false)
        local dataStores = createRobloxServices({ engine = fake.engine }).dataStores
        local list, versionAt = dataStores.listVersions, dataStores.versionAt
        if list == nil or versionAt == nil then
            error("the engine port has no version calls")
        end
        local pages = list("mygame", "u1234567890", 0, 1_900_000_000_000)
        expect.equal(fake.calls[#fake.calls], "ListVersionsAsync u1234567890 Ascending 0 1900000000000")
        expect.equal(pages:GetCurrentPage()[1].Version, "07")
        expect.equal((versionAt("mygame", "u1234567890", 1_800_000_000_000)), 40)
        expect.equal(fake.calls[#fake.calls], "GetVersionAtTimeAsync u1234567890 1800000000000")

        local bare = table.clone(fake.engine)
        bare.Enum = nil
        local bareList = createRobloxServices({ engine = bare }).dataStores.listVersions
        if bareList ~= nil then
            bareList("mygame", "u1234567890", 0, 0)
        end
        expect.equal(fake.calls[#fake.calls], "ListVersionsAsync u1234567890 nil 0 0", "the engine's default order")
    end)

    spec.test("the server port reads the job, the place and the build, and binds the close", function(expect)
        local fake = createEngine("8f14e45f-ceea-467f-a2b1-6c3d1a9e7b20", false)
        local services = createRobloxServices({ engine = fake.engine })
        expect.equal(services.server.jobId, "8f14e45f-ceea-467f-a2b1-6c3d1a9e7b20")
        expect.equal(services.server.placeId, 1234567890)
        expect.equal(services.server.build, "318")
        expect.equal(services.server.isStudio, false)
        services.server.bindToClose(function() end)
        expect.equal(#fake.closers, 1)

        local studio = createRobloxServices({ engine = createEngine("", true).engine, build = "dev" })
        expect.equal(studio.server.jobId, "studio-0f8fad5b-d9cb-469f-a165-70867728950e", "made up in Studio")
        expect.equal(studio.server.isStudio, true)
        expect.equal(studio.server.build, "dev")
    end)

    spec.test("the json port is HttpService:JSONEncode", function(expect)
        local services =
            createRobloxServices({ engine = createEngine("8f14e45f-ceea-467f-a2b1-6c3d1a9e7b20", false).engine })
        local json = services.json
        if json == nil then
            error("the engine port has no json")
        end
        expect.equal(json.encode(true), "json of true")
    end)

    spec.test("the tasks port wakes a parked thread with task.spawn, the engine's own resume", function(expect)
        local fake = createEngine("8f14e45f-ceea-467f-a2b1-6c3d1a9e7b20", false)
        local services = createRobloxServices({ engine = fake.engine })
        local arrived: unknown = nil
        local waiter = coroutine.create(function()
            arrived = coroutine.yield()
        end)
        coroutine.resume(waiter)
        services.tasks.resume(waiter, true)
        expect.equal(arrived, true)
        expect.equal(coroutine.status(waiter), "dead")
        expect.truthy(table.find(fake.calls, "task.spawn thread") ~= nil, "through task.spawn")
    end)

    spec.test("a cancelled delay cancels its thread, and a timer that ran is left alone", function(expect)
        local fake = createEngine("8f14e45f-ceea-467f-a2b1-6c3d1a9e7b20", false)
        local services = createRobloxServices({ engine = fake.engine })
        local ran = 0
        local cancelEarly = services.tasks.delay(30, function()
            ran += 1
        end)
        cancelEarly()
        expect.equal(coroutine.status(fake.timers[1]), "dead", "the thread is freed at once")
        expect.equal(fake.calls, { "task.cancel" })
        cancelEarly()
        expect.equal(#fake.calls, 1, "a dead thread is not cancelled again")

        local cancelLate: () -> () = function() end
        cancelLate = services.tasks.delay(30, function()
            ran += 1
            cancelLate()
        end)
        coroutine.resume(fake.timers[2])
        expect.equal(ran, 1, "only the timer that expired ran")
        expect.equal(#fake.calls, 1, "a running thread is not cancelled from inside")
    end)

    spec.test("a departure ends the visit of that Player object and no other", function(expect)
        local fake = createEngine("8f14e45f-ceea-467f-a2b1-6c3d1a9e7b20", false)
        local services = createRobloxServices({ engine = fake.engine })
        local players = services.players
        if players == nil then
            error("the engine port has no players")
        end
        local first = fake.player(1234567890)
        table.insert(fake.present, first)
        local events: { string } = {}
        local visits = 0
        players.observe(function(userId: number, left: (onLeft: () -> ()) -> ())
            visits += 1
            local visit = visits
            table.insert(events, `joined {userId} visit {visit}`)
            left(function()
                table.insert(events, `left {userId} visit {visit}`)
            end)
        end)
        expect.equal(events, { "joined 1234567890 visit 1" }, "a player already there is observed")

        -- The same player comes back before the old Player object was removed.
        local second = fake.player(1234567890)
        fake.added(second)
        fake.removing(first)
        expect.equal(events[#events], "left 1234567890 visit 1", "the old visit ended, not the new one")
        fake.removing(first)
        expect.equal(#events, 3, "and only once")
        fake.removing(second)
        expect.equal(events[#events], "left 1234567890 visit 2")

        players.kick(1234567890, "moved")
        expect.equal(fake.kicked, { "1234567890 moved" })
    end)

    spec.test("a teleport that did not start and an announced restart reach their listeners", function(expect)
        local fake = createEngine("8f14e45f-ceea-467f-a2b1-6c3d1a9e7b20", false)
        local services = createRobloxServices({ engine = fake.engine })
        local players, restartScheduled = services.players, services.server.restartScheduled
        local listen = if players ~= nil then players.teleportFailed else nil
        if listen == nil or restartScheduled == nil then
            error("the engine port lacks an event")
        end
        local failed: { string } = {}
        local stop = listen(function(userId: number, result: ServiceTypes.TeleportResult)
            table.insert(failed, `{userId} {result}`)
        end)
        -- TeleportInitFailed(player, teleportResult, errorMessage, placeId, teleportOptions).
        fake.teleportFailed(fake.player(1234567890), { Name = "Flooded" }, "too many requests", 1234567890, nil)
        fake.teleportFailed(fake.player(1234567890), { Name = "IsTeleporting" }, "under way", 1234567890, nil)
        fake.teleportFailed(fake.player(1234567890), { Name = "SomethingNew" }, "?", 1234567890, nil)
        expect.equal(
            failed,
            { "1234567890 Flooded", "1234567890 IsTeleporting", "1234567890 Failure" },
            "the user id and the result, an unknown result read as a failure"
        )
        stop()
        fake.teleportFailed(fake.player(1234567890), { Name = "Flooded" }, "too many requests", 1234567890, nil)
        expect.equal(#failed, 3, "nothing after the listener stopped")

        local announced: { number } = {}
        restartScheduled(function(restartAt: number)
            table.insert(announced, restartAt)
        end)
        -- ServerRestartScheduled(restartTime: DateTime, source, attributes).
        fake.restartScheduled({ UnixTimestamp = 1800000600 }, "DeveloperUpdate", {})
        expect.equal(announced, { 1800000600 }, "the earliest time of the restart, in Unix seconds")
    end)

    spec.test("the game's sinks get the errors and the events, and the output gets them without", function(expect)
        local event: ServiceTypes.LogEvent = { level = "error", step = "save", message = "the save failed" }
        local fake = createEngine("8f14e45f-ceea-467f-a2b1-6c3d1a9e7b20", false)
        local printed: { string } = {}
        local bare = table.clone(fake.engine)
        bare.warn = function(message: string)
            table.insert(printed, message)
        end
        local plain = createRobloxServices({ engine = bare })
        plain.report.fail("a listener raised")
        local log = plain.report.log
        if log ~= nil then
            log(event)
        end
        expect.equal(printed, { "[kura] error: a listener raised", "the save failed" })

        local failures: { string } = {}
        local events: { ServiceTypes.LogEvent } = {}
        local sunk = createRobloxServices({
            engine = bare,
            fail = function(message: string)
                table.insert(failures, message)
            end,
            log = function(received: ServiceTypes.LogEvent)
                table.insert(events, received)
            end,
        })
        sunk.report.fail("a listener raised")
        local sunkLog = sunk.report.log
        if sunkLog ~= nil then
            sunkLog(event)
        end
        expect.equal(failures, { "a listener raised" }, "the message as caught, with no prefix")
        expect.equal(events, { event })
        expect.equal(#printed, 2, "nothing more reached the output")
    end)

    spec.test("two instances over one engine, each with its own services, share one write window", function(expect)
        local fake = createEngine("8f14e45f-ceea-467f-a2b1-6c3d1a9e7b20", false)
        for _ = 1, 20 do
            table.insert(fake.present, fake.player(1234567890))
        end
        -- What `createStore` builds when the game gives no `services`: new services per instance.
        local playersServices = createRobloxServices({ engine = fake.engine })
        local worldsServices = createRobloxServices({ engine = fake.engine })
        local players, worlds = createBudget(playersServices, 0.5), createBudget(worldsServices, 0.5)
        for _ = 1, 180 do
            players.spend()
        end
        expect.equal(worlds.used(), 180, "the writes of the players' store count against the worlds' one")
        expect.truthy(worlds.waitFor("renewal") >= BudgetFormat.LEAST_WAIT_SECONDS, "over 0.85 of 200")
        expect.equal(playersServices.memoryStores, worldsServices.memoryStores, "one copy of the memory stores")
        expect.equal(playersServices.writes, worldsServices.writes, "one window, whose loads number the sessions")

        local quiet = createEngine("8f14e45f-ceea-467f-a2b1-6c3d1a9e7b21", false)
        for _ = 1, 20 do
            table.insert(quiet.present, quiet.player(1234567890))
        end
        local first = createBudget(createRobloxServices({ engine = quiet.engine }), 0.5)
        local second = createBudget(createRobloxServices({ engine = quiet.engine }), 0.5)
        expect.equal(first.used(), 0, "another engine counts its own writes")
        first.throttled("server")
        expect.truthy(second.waitFor("renewal") >= BudgetFormat.LEAST_WAIT_SECONDS, "a throttle code pauses both")
        expect.equal(worlds.waitFor("urgent"), 0, "a write that cannot wait is never held")
    end)
end
