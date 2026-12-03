-- The order of a shutdown (E4, design 7.7): the releases start with the records that would lose a
-- move of value, then progress, then the records whose release only lifts the lock; and a release
-- that fails during a shutdown tries again at the first step of the back-off, every time.
local KuraTypes = require("../../KuraTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createStore = require("../store/createStore")
local hostOf = require("../store/hostOf")

type Coins = { balance: number }
type Level = { reached: number }

type Stage = {
    world: TestingTypes.MemoryWorld,
    store: KuraTypes.Store,
    earn: KuraTypes.Operation<number, number>,
    climb: KuraTypes.Operation<number, number>,
    -- The keys of the writes of the server, in the order they were sent.
    sent: { string },
}

-- One instance with a slice of value (coins) and one of progress (a level), a plug-in that keeps
-- a zone, over a server whose writes are noted in the order they leave.
local function stage(): Stage
    local world = createMemoryWorld()
    local inner = world.server("job-a")
    local sent: { string } = {}
    local services: ServiceTypes.Services = table.clone(inner)
    services.dataStores = {
        get = function(name: string): ServiceTypes.DataStore
            local store = inner.dataStores.get(name)
            local noted = table.clone(store)
            noted.UpdateAsync = function(_: ServiceTypes.DataStore, key: string, transform: ServiceTypes.Transform)
                table.insert(sent, key)
                return store:UpdateAsync(key, transform)
            end
            return noted
        end,
        getFresh = inner.dataStores.getFresh,
    }
    local store = createStore({ services = services, storeName = "spec" })
    hostOf(store).register({
        name = "spec-notes",
        zones = { "notes" },
        merge = function(_: string, _: unknown, memory: unknown, _: KuraTypes.SaveContext): unknown
            return memory
        end,
    })
    local coins = store.slice<<Coins>>({
        key = "coins",
        default = { balance = 0 },
        valuables = {
            coins = function(data)
                return data.balance
            end,
        },
    })
    local level = store.slice<<Level>>({ key = "level", default = { reached = 0 } })
    return {
        world = world,
        store = store,
        earn = coins.operation({
            name = "Coins.earn",
            run = function(data, amount: number)
                return { balance = data.balance + amount }, data.balance + amount
            end,
        }),
        climb = level.operation({
            name = "Level.climb",
            run = function(data, steps: number)
                return { reached = data.reached + steps }, data.reached + steps
            end,
        }),
        sent = sent,
    }
end

-- The keys written from the `from`-th write on.
local function since(sent: { string }, from: number): { string }
    return table.move(sent, from, #sent, 1, {})
end

return function(spec: SpecTypes.Spec)
    spec.test("the shutdown releases the records that would lose a move of value first", function(expect)
        local made = stage()
        local sessions: { [number]: KuraTypes.Session } = {}
        for _, userId in { 1000000001, 1000000002, 1000000003, 1000000004 } do
            local loaded = made.store.loadAsync(userId)
            assert(loaded.ok, "the record did not load")
            sessions[userId] = loaded.value
        end
        -- 1 changes nothing, 2 makes progress, 3 earns coins, 4 changes the zone of a plug-in.
        made.store.apply(1000000002, made.climb, 1)
        made.store.apply(1000000003, made.earn, 5)
        hostOf(made.store).setZone(sessions[1000000004], "notes", { pending = "t-1" })
        local from = #made.sent + 1
        made.world.close("job-a")
        expect.equal(since(made.sent, from), { "u1000000003", "u1000000004", "u1000000002", "u1000000001" })
        expect.equal(made.world.failures, {})
    end)

    spec.test("a save with an unknown outcome goes before progress", function(expect)
        local made = stage()
        for _, userId in { 1000000001, 1000000002 } do
            assert(made.store.loadAsync(userId).ok, "the record did not load")
        end
        made.store.apply(1000000001, made.climb, 1)
        made.store.apply(1000000002, made.climb, 1)
        -- The periodic save of 2 lands and answers an error: its outcome is unknown.
        made.world.failNext("UpdateAsync", "u1000000002", "after")
        made.world.advance(10.5)
        made.store.apply(1000000002, made.climb, 1)
        local from = #made.sent + 1
        made.world.close("job-a")
        expect.equal(since(made.sent, from)[1], "u1000000002", "the save in doubt is settled first")
    end)

    spec.test("a release that fails during a shutdown tries again at the first step of the back-off", function(expect)
        local made = stage()
        assert(made.store.loadAsync(1000000001).ok, "the record did not load")
        made.store.apply(1000000001, made.earn, 5)
        for _ = 1, 3 do
            made.world.failNext("UpdateAsync", "u1000000001", "before")
        end
        made.world.close("job-a")
        -- Three tries fail; with a growing back-off the fourth would come after 1 + 2 + 4 s.
        made.world.advance(4)
        expect.equal(made.store.state(1000000001), "None", "released within 4 s")
        local later = createStore({ services = made.world.server("job-b"), storeName = "spec" })
        local coins = later.slice<<Coins>>({ key = "coins", default = { balance = 0 } })
        later.slice<<Level>>({ key = "level", default = { reached = 0 } })
        assert(later.loadAsync(1000000001).ok, "the next server did not load the record")
        local data = later.read(1000000001, coins)
        expect.equal(if data ~= nil then data.balance else nil, 5, "and the release carried the coins")
        expect.equal(made.world.failures, {})
    end)
end
