local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local declareCoins = require("./coins")
local eraseOnRequest = require("./eraseOnRequest")

local USER = 1234567890

-- One server of the docs game.
local function start(world: Testing.MemoryWorld, job: string)
    local store = Kura.createStore({ services = world.server(job), storeName = "docs" })
    local game = declareCoins(store)
    return store, game
end

-- A player with a profile, released. Answers its stored name.
local function playOnce(world: Testing.MemoryWorld)
    local store = start(world, "game")
    local loaded = store.loadAsync(USER)
    assert(loaded.ok, "loaded")
    assert(store.releaseAsync(loaded.value) == "Saved", "released")
    return store, store.nameOf(USER)
end

local function stored(world: Testing.MemoryWorld, name: Kura.Name): unknown
    return world.stored(name.store, name.key)
end

return function(spec: SpecTypes.Spec)
    spec.test("a player is reset by an admin, then erased", function(expect)
        local world = Testing.createMemoryWorld()
        local store, game = start(world, "a")
        local loaded = store.loadAsync(USER)
        assert(loaded.ok, "loaded")
        store.apply(USER, game.earn, 30)
        expect.equal(eraseOnRequest.resetPlayer(store, USER), "Reset (save: Saved).")
        expect.equal(store.read(USER, game.coins), { balance = 0 })
        expect.equal(store.releaseAsync(loaded.value), "Saved")

        local profile = store.nameOf(USER)
        expect.equal(eraseOnRequest.erasePlayer(store, USER), "Erased.")
        expect.equal(stored(world, profile), nil, "the profile is gone")
        expect.equal(world.failures, {})
    end)

    spec.test("a profile held by the tool's own server is erased", function(expect)
        local world = Testing.createMemoryWorld()
        local store, profile = playOnce(world)
        assert(store.loadAsync(USER).ok, "held here")
        expect.equal(eraseOnRequest.erasePlayer(store, USER), "Erased.")
        expect.equal(stored(world, profile), nil)
        expect.equal(world.failures, {})
    end)

    spec.test("a player on another server stops the erasure, and nothing is erased", function(expect)
        local world = Testing.createMemoryWorld()
        local game, profile = playOnce(world)
        assert(game.loadAsync(USER).ok, "playing again")
        local tool = start(world, "tool")
        local answer: string? = nil
        coroutine.wrap(function()
            answer = eraseOnRequest.erasePlayer(tool, USER)
        end)()
        world.advance(120)
        expect.equal(answer, "Not erased: Held, try again later.")
        expect.truthy(stored(world, profile) ~= nil, "the profile is kept")
        expect.equal(world.failures, {})
    end)

    spec.test("a run that stopped on the profile's removal is finished by the next one", function(expect)
        local world = Testing.createMemoryWorld()
        local _, profile = playOnce(world)
        world.failNext("RemoveAsync", profile.key, "before")
        local tool = start(world, "tool")
        expect.equal(eraseOnRequest.erasePlayer(tool, USER), "Not erased: SaveFailed, try again later.")
        expect.truthy(stored(world, profile) ~= nil, "marked, not removed")
        expect.equal(eraseOnRequest.erasePlayer(start(world, "tool-again"), USER), "Erased.")
        expect.equal(stored(world, profile), nil)
        expect.equal(world.failures, {})
    end)
end
