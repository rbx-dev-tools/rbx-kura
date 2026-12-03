-- The support calls made from a Luau Execution task (requirements X2, X5): an instance with its
-- own server id and no player, beside a live server of the game. While that server holds the
-- record, reset, restore and erasure are refused and write nothing; once it released, they land.
-- A task killed in the middle of an erasure leaves a marked record, which no load takes and a
-- rerun removes. The same on real servers: `bench/realcore`, scenario `support`.
--
-- Idea of a simulated task beside live servers: Scribe, `test/Specs/sim/SimOpenCloudTask.spec.luau`
-- (MIT). No code copied.
local KuraTypes = require("../../KuraTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local asTable = require("../../libraries/asTable")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")

local USER_ID = 1234567890
local HOUR = 3600

type Calls = { writes: number, removals: number }

-- A world whose server `jobId` counts what it writes. With `killAtRemoval`, its first removal
-- never answers and the server stops there, as a task cut by its time limit.
local function watched(
    world: TestingTypes.MemoryWorld,
    jobId: string,
    killAtRemoval: boolean?
): (TestingTypes.MemoryWorld, Calls)
    local calls: Calls = { writes = 0, removals = 0 }
    local wrapped = table.clone(world)
    wrapped.server = function(asked: string): ServiceTypes.Services
        local services = world.server(asked)
        if asked ~= jobId then
            return services
        end
        local get = services.dataStores.get
        services.dataStores.get = function(name: string): ServiceTypes.DataStore
            local store = get(name)
            return {
                UpdateAsync = function(
                    _,
                    key: string,
                    transform: ServiceTypes.Transform
                ): (unknown, ServiceTypes.KeyInfo?)
                    return store:UpdateAsync(key, function(stored, info)
                        local value, userIds, metadata = transform(stored, info)
                        if value ~= nil then
                            calls.writes += 1
                        end
                        return value, userIds, metadata
                    end)
                end,
                SetAsync = function(_, key: string, value: unknown): string
                    calls.writes += 1
                    return store:SetAsync(key, value)
                end,
                RemoveAsync = function(_, key: string): (unknown, ServiceTypes.KeyInfo?)
                    if killAtRemoval then
                        world.stop(jobId)
                        coroutine.yield()
                    end
                    calls.removals += 1
                    local remove = assert(store.RemoveAsync, "the memory world removes keys")
                    return remove(store, key)
                end,
            }
        end
        return services
    end
    return wrapped, calls
end

-- Runs a call that waits for the service in its own thread, and moves the clocks past it.
local function answerOf(world: TestingTypes.MemoryWorld, call: () -> unknown): unknown
    local answer: unknown = nil
    coroutine.wrap(function()
        answer = call()
    end)()
    world.advance(120)
    return answer
end

local function storedOf(world: TestingTypes.MemoryWorld, store: KuraTypes.Store): unknown
    local name = store.nameOf(USER_ID)
    return world.stored(name.store, name.key)
end

local function field(value: unknown, ...: string): unknown
    local at: unknown = value
    for _, key in { ... } do
        local fields = asTable(at)
        if fields == nil then
            return nil
        end
        at = fields[key]
    end
    return at
end

return function(spec: SpecTypes.Spec)
    spec.test("a task writes nothing while a live server holds the record, then its calls land", function(expect)
        local memory = createMemoryWorld()
        local world, calls = watched(memory, "task-1")
        local game = createCoinsGame(world, "job-a")
        local first = game.store.loadAsync(USER_ID)
        assert(first.ok, "loaded")
        game.store.apply(USER_ID, game.earn, 40)
        expect.equal(game.store.releaseAsync(first.value), "Saved")
        world.advance(2 * HOUR)
        local held = game.store.loadAsync(USER_ID)
        assert(held.ok, "playing again")
        game.store.apply(USER_ID, game.earn, 2)
        expect.equal(game.store.saveAsync(USER_ID), "Saved")

        local task = createCoinsGame(world, "task-1")
        local listed = task.store.listVersionsAsync(USER_ID)
        assert(listed.ok, "listed")
        local at = listed.value[1].createdMs
        local refused = { ok = false, reason = "Held" }
        expect.equal(
            answerOf(world, function()
                return task.store.resetAsync(USER_ID)
            end),
            refused,
            "reset"
        )
        expect.equal(
            answerOf(world, function()
                return task.store.restoreAsync(USER_ID, at)
            end),
            refused,
            "restore"
        )
        expect.equal(
            answerOf(world, function()
                return task.store.eraseAsync(USER_ID)
            end),
            refused,
            "erase"
        )
        expect.equal(calls, { writes = 0, removals = 0 }, "the task wrote nothing")
        expect.equal(game.balance(USER_ID), 42, "the player plays on")
        expect.equal(game.store.saveAsync(USER_ID), "Saved", "and still owns the record")

        expect.equal(game.store.releaseAsync(held.value), "Saved")
        expect.equal(task.store.restoreAsync(USER_ID, at), { ok = true, value = "Saved" })
        expect.equal(field(storedOf(world, task.store), "data", "coins", "balance"), 40, "restored")
        expect.equal(task.store.resetAsync(USER_ID), { ok = true, value = "Saved" })
        expect.equal(field(storedOf(world, task.store), "data", "coins", "balance"), 0, "reset")
        expect.equal(task.store.eraseAsync(USER_ID), { ok = true, value = nil })
        expect.equal(storedOf(world, task.store), nil, "erased")
        expect.equal(calls.removals, 2, "the record and its quarantine copy")
        expect.equal(world.failures, {})
    end)

    spec.test("a task killed between the mark and the removal is finished by a rerun", function(expect)
        local memory = createMemoryWorld()
        local world, calls = watched(memory, "task-1", true)
        local game = createCoinsGame(world, "job-a")
        local loaded = game.store.loadAsync(USER_ID)
        assert(loaded.ok, "loaded")
        game.store.apply(USER_ID, game.earn, 40)
        expect.equal(game.store.releaseAsync(loaded.value), "Saved")

        local task = createCoinsGame(world, "task-1")
        local answered = false
        coroutine.wrap(function()
            task.store.eraseAsync(USER_ID)
            answered = true
        end)()
        world.advance(HOUR)
        expect.equal(answered, false, "the task is gone")
        expect.equal(calls.removals, 0)
        expect.truthy(field(storedOf(world, game.store), "meta", "erased") ~= nil, "the record stays marked")

        local load = game.store.loadAsync(USER_ID)
        expect.equal(load.ok == false and load.reason, "Erased", "no server takes it")

        local rerun = createCoinsGame(world, "task-2")
        expect.equal(rerun.store.eraseAsync(USER_ID), { ok = true, value = nil })
        expect.equal(storedOf(world, game.store), nil, "the key is gone")
        expect.equal(world.failures, {})
    end)
end
