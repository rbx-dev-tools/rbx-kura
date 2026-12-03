local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local declareCoins = require("./coins")
local eraseOnRequest = require("./eraseOnRequest")

local USER = 1234567890

-- One server of the docs game, with a slot kind.
local function start(world: Testing.MemoryWorld, job: string)
    local store = Kura.createStore({
        services = world.server(job),
        storeName = "docs",
        kinds = { slot = { maxSlots = 2 } },
    })
    local game = declareCoins(store)
    store.slice({ key = "world", default = { blocks = 0 }, kind = "slot" })
    return store, game
end

-- A player with a profile and one slot, both released. Answers the two ids' stored names.
local function playOnce(world: Testing.MemoryWorld)
    local store = start(world, "game")
    local loaded = store.loadAsync(USER)
    assert(loaded.ok, "loaded")
    local slot = store.idOf({ kind = "slot", userId = USER, slot = "main" })
    assert(store.createRecordAsync(slot).ok, "a slot")
    assert(store.releaseAsync(loaded.value) == "Saved", "released")
    return store, store.nameOf(USER), store.nameOf(slot)
end

local function stored(world: Testing.MemoryWorld, name: Kura.Name): unknown
    return world.stored(name.store, name.key)
end

local function refusal(reason: string): string
    return `Not erased: the profile did not load ({reason}), so nothing was erased.`
end

return function(spec: SpecTypes.Spec)
    spec.test("a player is reset by an admin, then erased with every record of theirs", function(expect)
        local world = Testing.createMemoryWorld()
        local store, game = start(world, "a")
        local loaded = store.loadAsync(USER)
        assert(loaded.ok, "loaded")
        store.apply(USER, game.earn, 30)
        local slot = store.idOf({ kind = "slot", userId = USER, slot = "main" })
        local created = store.createRecordAsync(slot)
        assert(created.ok, "a slot")
        expect.equal(eraseOnRequest.resetPlayer(store, USER), "Reset (save: Saved).")
        expect.equal(store.read(USER, game.coins), { balance = 0 })
        expect.equal(store.releaseAsync(loaded.value), "Saved")

        local profile = store.nameOf(USER)
        local slotName = store.nameOf(slot)
        expect.equal(eraseOnRequest.erasePlayer(store, USER), "Erased.")
        expect.equal(stored(world, profile), nil, "the profile is gone")
        expect.equal(stored(world, slotName), nil, "and the slot")
        expect.equal(world.failures, {})
    end)

    spec.test("a profile held by the tool's own server is erased with its slots", function(expect)
        local world = Testing.createMemoryWorld()
        local store, profile, slot = playOnce(world)
        assert(store.loadAsync(USER).ok, "held here")
        expect.equal(eraseOnRequest.erasePlayer(store, USER), "Erased.")
        expect.equal(stored(world, profile), nil)
        expect.equal(stored(world, slot), nil)
        expect.equal(world.failures, {})
    end)

    spec.test("a profile that does not load stops the erasure, and nothing is erased", function(expect)
        local broken: { [string]: unknown } = {
            Corrupt = "not a record",
            NewerData = { format = 99, data = {}, meta = {} },
        }
        for reason, value in broken do
            local world = Testing.createMemoryWorld()
            local _, profile, slot = playOnce(world)
            local slotBefore = stored(world, slot)
            world.put(profile.store, profile.key, value)
            local tool = start(world, "tool")
            expect.equal(eraseOnRequest.erasePlayer(tool, USER), refusal(reason))
            expect.equal(stored(world, profile), value, `{reason}: the profile is kept`)
            expect.equal(stored(world, slot), slotBefore, `{reason}: the slot is kept`)
        end
    end)

    spec.test("a read that fails stops the erasure, and nothing is erased", function(expect)
        local world = Testing.createMemoryWorld()
        local _, profile, slot = playOnce(world)
        local profileBefore, slotBefore = stored(world, profile), stored(world, slot)
        local failing = table.clone((start(world, "tool")))
        failing.loadAsync = function(_id, _cancelled, _mode): Kura.ResultOf<Kura.Session, Kura.LoadReason>
            return { ok = false, reason = "ReadFailed" }
        end
        expect.equal(eraseOnRequest.erasePlayer(failing, USER), refusal("ReadFailed"))
        expect.equal(stored(world, profile), profileBefore)
        expect.equal(stored(world, slot), slotBefore)
    end)

    spec.test("a player on another server stops the erasure, and nothing is erased", function(expect)
        local world = Testing.createMemoryWorld()
        local game, profile, slot = playOnce(world)
        assert(game.loadAsync(USER).ok, "playing again")
        local tool = start(world, "tool")
        local answer: string? = nil
        coroutine.wrap(function()
            answer = eraseOnRequest.erasePlayer(tool, USER)
        end)()
        world.advance(120)
        expect.equal(answer, refusal("Held"))
        expect.truthy(stored(world, profile) ~= nil, "the profile is kept")
        expect.truthy(stored(world, slot) ~= nil, "the slot is kept")
        expect.equal(world.failures, {})
    end)

    spec.test("a run that stopped on the profile's removal is finished by the next one", function(expect)
        local world = Testing.createMemoryWorld()
        local _, profile, slot = playOnce(world)
        world.failNext("RemoveAsync", profile.key, "before")
        local tool = start(world, "tool")
        expect.equal(eraseOnRequest.erasePlayer(tool, USER), "Not erased: SaveFailed, try again later.")
        expect.truthy(stored(world, profile) ~= nil, "marked, not removed")
        expect.equal(stored(world, slot), nil, "every slot went first")
        expect.equal(eraseOnRequest.erasePlayer(start(world, "tool-again"), USER), "Erased.")
        expect.equal(stored(world, profile), nil)
        expect.equal(world.failures, {})
    end)
end
