-- Who resumes the threads of the game that wait on the library (requirement E12, design 23.3):
-- the thread `BindToClose` called comes back from the engine's own wait, and a thread parked in
-- `releaseAsync` is woken through the tasks port, never by a `coroutine.resume` of the library.
-- The game is told the shutdown began (E4, design 32.1): `closing()` and `signals.closing`.
local PlayerDataTypes = require("../../PlayerDataTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createPlayerData = require("../store/createPlayerData")

local USER_ID = 1234567890
local KEY = "u1234567890"

type Watched = {
    playerData: PlayerDataTypes.PlayerData,
    services: ServiceTypes.Services,
    -- How each thread was last resumed: by the engine's wait, or through the port.
    lastWake: { [thread]: "wait" | "resume" },
    -- What the thread of the BindToClose callback was last resumed by when it returned.
    closedAfter: () -> string?,
}

-- One instance on a server of the world whose tasks port notes who wakes which thread.
local function watch(world: TestingTypes.MemoryWorld, jobId: string): Watched
    local inner = world.server(jobId)
    local lastWake: { [thread]: "wait" | "resume" } = {}
    local closedAfter: string? = nil
    local services: ServiceTypes.Services = {
        dataStores = inner.dataStores,
        clocks = inner.clocks,
        tasks = {
            spawn = inner.tasks.spawn,
            delay = inner.tasks.delay,
            wait = function(seconds: number): number
                local waited = inner.tasks.wait(seconds)
                lastWake[coroutine.running()] = "wait"
                return waited
            end,
            resume = function(waiter: thread, arrived: boolean)
                lastWake[waiter] = "resume"
                inner.tasks.resume(waiter, arrived)
            end,
        },
        server = {
            jobId = inner.server.jobId,
            placeId = inner.server.placeId,
            build = inner.server.build,
            isStudio = inner.server.isStudio,
            bindToClose = function(callback: () -> ())
                inner.server.bindToClose(function()
                    callback()
                    closedAfter = lastWake[coroutine.running()] or "nothing"
                end)
            end,
        },
        random = inner.random,
        report = inner.report,
    }
    local playerData = createPlayerData({ services = services, game = "spec", dataVersion = 1, environment = "test" })
    return {
        playerData = playerData,
        services = services,
        lastWake = lastWake,
        closedAfter = function(): string?
            return closedAfter
        end,
    }
end

return function(spec: SpecTypes.Spec)
    spec.test("the shutdown returns on the thread it was called on, from the engine's own wait", function(expect)
        local world = createMemoryWorld()
        local game = watch(world, "job-a")
        expect.truthy(game.playerData.loadAsync(USER_ID).ok)
        -- The release of the shutdown fails once, so the callback has something to wait for.
        world.failNext("UpdateAsync", KEY, "before")
        world.close("job-a")
        expect.equal(game.closedAfter(), nil, "the callback waits for the release")
        world.advance(5)
        expect.equal(game.closedAfter(), "wait", "resumed by tasks.wait, not by a gate of the library")
        expect.equal(#world.failures, 0)
    end)

    spec.test("a shutdown with nothing to wait for returns without yielding", function(expect)
        local world = createMemoryWorld()
        local game = watch(world, "job-a")
        expect.truthy(game.playerData.loadAsync(USER_ID).ok)
        world.close("job-a")
        expect.equal(game.closedAfter(), "nothing", "the release landed inside the call")
    end)

    spec.test("a thread parked in releaseAsync is woken through the tasks port", function(expect)
        local world = createMemoryWorld()
        local game = watch(world, "job-a")
        local loaded = game.playerData.loadAsync(USER_ID)
        expect.truthy(loaded.ok)
        if not loaded.ok then
            return
        end
        world.failNext("UpdateAsync", KEY, "before")
        local outcome: PlayerDataTypes.SaveOutcome? = nil
        local waiter = coroutine.create(function()
            outcome = game.playerData.releaseAsync(loaded.value)
        end)
        coroutine.resume(waiter)
        expect.equal(outcome, nil, "the release waits for its retry")
        world.advance(5)
        expect.equal(outcome, "Saved")
        expect.equal(game.lastWake[waiter], "resume")
    end)

    spec.test("a thread parked in loadAsync behind another server is woken through the tasks port", function(expect)
        local world = createMemoryWorld()
        local holder = watch(world, "job-a")
        local taker = watch(world, "job-b")
        expect.truthy(holder.playerData.loadAsync(USER_ID).ok)
        local result: PlayerDataTypes.Result<PlayerDataTypes.Session>? = nil
        local waiter = coroutine.create(function()
            result = taker.playerData.loadAsync(USER_ID)
        end)
        coroutine.resume(waiter)
        expect.equal(result, nil, "the record is held elsewhere")
        world.advance(30)
        expect.truthy(result ~= nil and result.ok, "the holder released on request")
        -- In the memory world a call answers inside the call, so the only yields of this load are
        -- its polls, which are waits of the engine.
        expect.equal(taker.lastWake[waiter], "wait")
        expect.equal(#world.failures, 0)
    end)
    spec.test("the game is told the shutdown began, once, before any plug-in and any release", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local playerData = game.playerData
        local order: { string } = {}
        playerData.host.register({
            name = "watcher",
            zones = {},
            beforeClose = function()
                table.insert(order, "plug-in")
            end,
        })
        playerData.signals.closing.connect(function()
            table.insert(order, `game closing={playerData.closing()} state={playerData.state(USER_ID)}`)
            -- Work the game would start now is refused: it stops starting it.
            local refused = playerData.loadAsync(1234567891)
            table.insert(order, if refused.ok then "loaded" else refused.reason)
        end)
        playerData.signals.released.connect(function(_id, _how, reason)
            table.insert(order, `released {reason}`)
        end)
        expect.truthy(playerData.loadAsync(USER_ID).ok, "loaded")
        expect.equal(playerData.closing(), false)
        world.close("job-a")
        world.advance(5)
        world.close("job-a")
        world.advance(5)
        expect.equal(order, {
            "game closing=true state=Held",
            "Closing",
            "plug-in",
            "released Shutdown",
        }, "once, first")
        expect.equal(playerData.closing(), true, "for good")
        expect.equal(#world.failures, 0)
    end)

    spec.test("a closing listener that raises or yields is reported and stops nothing", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        game.playerData.signals.closing.connect(function()
            error("broken listener")
        end)
        game.playerData.signals.closing.connect(function()
            coroutine.yield()
        end)
        expect.truthy(game.playerData.loadAsync(USER_ID).ok, "loaded")
        world.close("job-a")
        world.advance(5)
        expect.equal(game.playerData.state(USER_ID), "None", "released all the same")
        expect.equal(#world.failures, 2, "both reported")
    end)
end
