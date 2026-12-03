-- The id of a session is unique on its server, whatever instance made it (design 7.2). Two
-- instances of one store name on one server (two feature scripts that each call `createStore`)
-- must never name a session alike: a load would adopt the other's lease as its own, and two
-- holders would write the record, each believing its saves landed.
local KuraTypes = require("../../KuraTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local asTable = require("../../libraries/asTable")
local bindPlayers = require("../store/bindPlayers")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createStore = require("../store/createStore")

local USER_ID = 1234567890
local STORE, KEY = "PlayerData", "u1234567890"

type Coins = { balance: number }
-- `holds` reads the slice where it was declared: one solver does not instantiate `read` through
-- a field typed `Slice<Coins>`.
type Game = { store: KuraTypes.Store, holds: () -> boolean, earn: KuraTypes.Operation<number, number> }

-- One feature script: its own instance of the store name, over the services of the one server.
local function feature(services: ServiceTypes.Services): Game
    local store = createStore({ services = services, storeName = STORE })
    local coins = store.slice<<Coins>>({ key = "coins", default = { balance = 0 } })
    local earn = coins.operation({
        name = "Coins.earn",
        run = function(data, amount: number)
            return { balance = data.balance + amount }, data.balance + amount
        end,
    })
    return {
        store = store,
        holds = function(): boolean
            return store.read(USER_ID, coins) ~= nil
        end,
        earn = earn,
    }
end

local function storedBalance(world: TestingTypes.MemoryWorld): number?
    local record = asTable(world.stored(STORE, KEY))
    local data = if record then asTable(record.data) else nil
    local coins = if data then asTable(data.coins) else nil
    return if coins and type(coins.balance) == "number" then coins.balance else nil
end

local function ownerSession(world: TestingTypes.MemoryWorld): unknown
    local record = asTable(world.stored(STORE, KEY))
    local meta = if record then asTable(record.meta) else nil
    local owner = if meta then asTable(meta.owner) else nil
    return if owner then owner.sessionId else nil
end

return function(spec: SpecTypes.Spec)
    spec.test("two instances of one store name on one server never share a session id", function(expect)
        local world = createMemoryWorld()
        -- One job id, as on a live server: Studio would hide the case under a GUID per services.
        local services = world.server("job")
        local first, second = feature(services), feature(services)
        local games: { Game } = { first, second }
        -- Every coin a game was told was earned and saved.
        local acknowledged = 0
        local function earnAndSave(game: Game, amount: number)
            if not game.holds() then
                return
            end
            local earned = game.store.apply(USER_ID, game.earn, amount)
            if earned.ok and game.store.saveAsync(USER_ID) == "Saved" then
                acknowledged += amount
            end
        end

        expect.truthy(first.store.loadAsync(USER_ID).ok, "the first instance loads")
        earnAndSave(first, 10)
        services.tasks.spawn(function()
            second.store.loadAsync(USER_ID)
        end)
        for _ = 1, 6 do
            world.advance(10)
            local holders = 0
            for _, game in games do
                if game.holds() then
                    holders += 1
                end
            end
            expect.truthy(holders <= 1, "never two holders of one record on one server")
            earnAndSave(first, 7)
            earnAndSave(second, 5)
        end
        expect.equal(storedBalance(world), acknowledged, "every save a game was told of landed")
        expect.equal(ownerSession(world), "job#2", "the second instance names its session apart")
        expect.equal(world.failures, {}, "no defect reported")
    end)

    spec.test("two feature scripts that each bind players lose nothing at the departure", function(expect)
        local world = createMemoryWorld()
        local services = world.server("job")
        local first, second = feature(services), feature(services)
        local games: { Game } = { first, second }
        bindPlayers(first.store, nil)
        bindPlayers(second.store, nil)
        world.players("job").join(USER_ID)
        local acknowledged = 0
        for _ = 1, 6 do
            world.advance(10)
            for _, game in games do
                if game.holds() then
                    local earned = game.store.apply(USER_ID, game.earn, 3)
                    if earned.ok and game.store.saveAsync(USER_ID) == "Saved" then
                        acknowledged += 3
                    end
                end
            end
        end
        world.players("job").leave(USER_ID)
        world.advance(60)
        expect.truthy(acknowledged > 0, "one of them held the record")
        expect.equal(storedBalance(world), acknowledged, "every save a game was told of landed")
        expect.equal(world.failures, {}, "no defect reported")
    end)
end
