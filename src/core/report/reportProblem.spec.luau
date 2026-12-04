-- The problems a game must notice (requirement X8): each kind the core reports, provoked on the
-- memory world, comes once on `signals.problem` with the store and the key of its record, and is
-- printed as one line whether a listener is connected or not.
local KuraTypes = require("../../KuraTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SessionFormat = require("../session/SessionFormat")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createStore = require("../store/createStore")

local USER = 1234567890
local STORE, KEY = "spec", "u1234567890"

type Coins = { balance: number }

-- Every problem the store reports, in order.
local function watch(store: KuraTypes.Store): { KuraTypes.Problem }
    local seen: { KuraTypes.Problem } = {}
    store.signals.problem.connect(function(problem)
        table.insert(seen, problem)
    end)
    return seen
end

-- The kinds of a list of problems, in order.
local function kindsOf(problems: { KuraTypes.Problem }): { KuraTypes.ProblemKind }
    local kinds: { KuraTypes.ProblemKind } = {}
    for _, problem in problems do
        table.insert(kinds, problem.kind)
    end
    return kinds
end

-- A store whose next writes raise the messages queued in `raise`, first in first out.
local function raisingStore(world: TestingTypes.MemoryWorld, raise: { string }): KuraTypes.Store
    local services = world.server("job-a")
    local get = services.dataStores.get
    services.dataStores.get = function(name: string): ServiceTypes.DataStore
        local dataStore = get(name)
        return {
            UpdateAsync = function(_, key: string, transform: ServiceTypes.Transform)
                local message = table.remove(raise, 1)
                if message ~= nil then
                    error(message, 0)
                end
                return dataStore:UpdateAsync(key, transform)
            end,
            SetAsync = function(_, key: string, value: unknown): string
                return dataStore:SetAsync(key, value)
            end,
        }
    end
    local store = createStore({ services = services, storeName = STORE })
    local empty: Coins = { balance = 0 }
    store.slice({ key = "coins", default = empty })
    return store
end

return function(spec: SpecTypes.Spec)
    spec.test("a failed save is one SaveFailed: one line, then the signal with the record's key", function(expect)
        local world = createMemoryWorld()
        local raise: { string } = {}
        local store = raisingStore(world, raise)
        assert(store.loadAsync(USER).ok, "loaded")
        local name = store.nameOf(USER)
        expect.equal({ name.store, name.key }, { STORE, KEY })

        -- No listener: the problem is the one line of the console.
        table.insert(raise, "103: Value is not allowed in a data store")
        expect.equal(store.saveAsync(USER), "Failed")
        expect.equal(world.warnings, {
            `SaveFailed spec/u1234567890: the save failed (the data store call raised: 103: Value is not `
                .. "allowed in a data store); Kura tries again",
        })

        -- With a listener: it gets the problem, and the line is still printed, once. A save lands
        -- first, or the next failure would be the same streak.
        expect.equal(store.saveAsync(USER), "Saved")
        local problems = watch(store)
        table.insert(raise, "103: Value is not allowed in a data store")
        expect.equal(store.saveAsync(USER), "Failed")
        -- Two failed calls in a row also turn the health of the data stores to Degraded.
        expect.equal(kindsOf(problems), { "Unhealthy", "SaveFailed" })
        expect.equal(#world.warnings, 3, "one line each")
        local problem = problems[2]
        expect.equal(problem.kind, "SaveFailed")
        expect.equal(problem.id, USER)
        expect.equal(problem.store, name.store)
        expect.equal(problem.key, name.key)
        expect.equal(problem.server, "job-a")
        expect.equal(problem.transaction, nil)
        expect.equal(type(problem.at), "number")
        expect.truthy(string.find(problem.detail, "103: Value is not allowed", 1, true) ~= nil, problem.detail)
        expect.truthy(table.isfrozen(problem), "the event is frozen")
        expect.equal(world.warnings[3], `SaveFailed {name.store}/{name.key}: {problem.detail}`)
    end)

    spec.test("a save with no sure answer is SaveUnknown, and a throttle code is Throttled", function(expect)
        local world = createMemoryWorld()
        local raise: { string } = {}
        local store = raisingStore(world, raise)
        assert(store.loadAsync(USER).ok, "loaded")
        local problems = watch(store)
        world.failNext("UpdateAsync", KEY, "after")
        expect.equal(store.saveAsync(USER), "Unknown")
        expect.equal(store.saveAsync(USER), "Saved")
        table.insert(raise, "StandardWrite request was throttled by experience limits.")
        expect.equal(store.saveAsync(USER), "Unknown")
        expect.equal(kindsOf(problems), { "SaveUnknown", "Unhealthy", "Throttled" })
        expect.equal(#world.warnings, 3, "one line each")
        expect.equal(problems[3].key, KEY)
    end)

    spec.test("a streak of failed saves of one record is one problem, until a save lands", function(expect)
        local world = createMemoryWorld()
        local raise: { string } = {}
        local store = raisingStore(world, raise)
        assert(store.loadAsync(USER).ok, "loaded")
        local problems = watch(store)
        for _ = 1, 3 do
            table.insert(raise, "103: Value is not allowed in a data store")
            expect.equal(store.saveAsync(USER), "Failed")
        end
        expect.equal(store.saveAsync(USER), "Saved")
        table.insert(raise, "103: Value is not allowed in a data store")
        expect.equal(store.saveAsync(USER), "Failed")
        local saves = 0
        for _, problem in problems do
            if problem.kind == "SaveFailed" then
                saves += 1
            end
        end
        expect.equal(saves, 2, "the first of each streak")
    end)

    spec.test("a corrupt record is Corrupt, with where its raw value is", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local problems = watch(game.store)
        world.put(STORE, KEY, "garbage")
        local loaded = game.store.loadAsync(USER)
        expect.equal(if loaded.ok then "ok" else loaded.reason, "Corrupt")
        expect.equal(kindsOf(problems), { "Corrupt" })
        expect.equal(problems[1].key, KEY)
        expect.truthy(string.find(problems[1].detail, "a copy is in quarantine", 1, true) ~= nil, problems[1].detail)
        expect.equal(#world.warnings, 1, "one line")
    end)

    spec.test("an outage is Unhealthy for the server, then LoadFailed for the load", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local problems = watch(game.store)
        world.setOutage(true)
        local result = game.startLoad(USER)
        world.advance(SessionFormat.LOAD_TIMEOUT_SECONDS + 10)
        local loaded = result()
        expect.equal(if loaded == nil then "running" elseif loaded.ok then "ok" else loaded.reason, "Timeout")
        expect.equal(kindsOf(problems), { "Unhealthy", "Unhealthy", "LoadFailed" })
        expect.equal(problems[1].id, nil, "a problem of the server")
        expect.equal(problems[1].key, nil)
        expect.equal(problems[1].store, STORE, "the store of the instance")
        expect.equal(problems[3].detail, "the load stopped (Timeout)")
        expect.equal(problems[3].key, KEY)
    end)

    spec.test("a holder whose record was taken while it was frozen reports SessionLost", function(expect)
        local world = createMemoryWorld()
        local first, second = createCoinsGame(world, "job-a"), createCoinsGame(world, "job-b")
        first.store.loadAsync(USER)
        local problems = watch(first.store)
        world.freeze("job-a")
        local result = second.startLoad(USER)
        world.advance(60)
        local loaded = result()
        expect.truthy(loaded ~= nil and loaded.ok, "taken by the second server")
        world.thaw("job-a")
        world.advance(1)
        expect.equal(kindsOf(problems), { "SessionLost" })
        expect.equal(problems[1].server, "job-a")
        expect.equal(problems[1].key, KEY)
    end)

    spec.test("a release that never lands is ReleaseFailed, after its failed saves", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local loaded = game.store.loadAsync(USER)
        assert(loaded.ok, "loaded")
        game.store.apply(USER, game.earn, 5)
        local problems = watch(game.store)
        world.setOutage(true)
        world.server("job-a").tasks.spawn(function()
            game.store.releaseAsync(loaded.value)
        end)
        world.advance(SessionFormat.RELEASE_GIVE_UP_SECONDS + 5)
        local kinds = kindsOf(problems)
        expect.equal(kinds[#kinds], "ReleaseFailed")
        local tried = false
        for _, kind in kinds do
            tried = tried or kind == "SaveUnknown"
        end
        expect.truthy(tried, "each try of the release was told")
        expect.equal(problems[#problems].key, KEY)
    end)

    spec.test("a refused beforeSave value is CollectRefused", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        assert(game.store.loadAsync(USER).ok, "loaded")
        game.coins.beforeSave(function(_, _): Coins?
            return { balance = -1 }
        end)
        local problems = watch(game.store)
        expect.equal(game.store.saveAsync(USER), "Saved", "the save goes on")
        expect.equal(kindsOf(problems), { "CollectRefused" })
        expect.truthy(string.find(problems[1].detail, 'slice "coins"', 1, true) ~= nil, problems[1].detail)
        expect.equal(#world.warnings, 1)
    end)
end
