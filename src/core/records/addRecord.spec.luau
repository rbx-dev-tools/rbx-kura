-- Requirements N7 and N8, the creation of a slot and of a member record: the steps in their order
-- (the world's members, the profile's index, the key), the checks of `loadAsync`, the bound, the
-- kinds, and a crash after each step followed by a new load that leaves index, members and keys
-- in agreement.
local KuraTypes = require("../../KuraTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local asTable = require("../../libraries/asTable")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createRecordsGame = require("../../testing/createRecordsGame")
local createStore = require("../store/createStore")

local PLAYER = 1234567890
local WORLD = "plot-17"

-- The repairs a world logged (N8): the outcome of each event `repair`, in order.
local function repairs(world: TestingTypes.MemoryWorld): { string }
    local outcomes: { string } = {}
    for _, event in world.logs do
        if event.step == "repair" and event.level == "info" then
            table.insert(outcomes, event.outcome or "")
        end
    end
    return outcomes
end

local function reasonOf<R>(result: KuraTypes.Result<R>?): string
    if result == nil then
        return "running"
    elseif result.ok then
        return "ok"
    end
    return result.reason
end

-- The state of one entry of a zone as stored, "absent" when it holds none.

-- The `meta` of a stored record, empty when there is none.
local function metaOf(stored: unknown): { [unknown]: unknown }
    local record = asTable(stored)
    return (if record ~= nil then asTable(record.meta) else nil) or {}
end

local function stateIn(zone: unknown, key: string): unknown
    local entries = asTable(zone)
    local entry = if entries ~= nil then asTable(entries[key]) else nil
    return if entry ~= nil then entry.state else "absent"
end

return function(spec: SpecTypes.Spec)
    spec.test("a slot is listed, then written, then ready; it holds the slices of its kind", function(expect)
        local world = createMemoryWorld()
        local game = createRecordsGame(world, "job-a")
        local store = game.store
        local slot = game.slot(PLAYER, "1")
        expect.equal(slot, "slot/u1234567890.s1")
        expect.equal(reasonOf(store.createRecordAsync(slot)), "NotLoaded", "no profile here")
        expect.truthy(store.loadAsync(PLAYER).ok)

        local created = store.createRecordAsync(slot)
        expect.equal(reasonOf(created), "ok")
        expect.equal(stateIn(game.storedZone(PLAYER, "index"), "s1"), "creating", "saved before the key")
        expect.truthy(game.storedKey(slot) ~= nil, "the first load wrote the key")
        expect.equal(store.saveAsync(PLAYER), "Saved")
        expect.equal(stateIn(game.storedZone(PLAYER, "index"), "s1"), "ready")
        expect.equal(store.listRecords(PLAYER), {
            { id = slot, subject = { kind = "slot", userId = PLAYER, slot = "1" }, state = "ready" },
        })
        expect.equal(reasonOf(store.createRecordAsync(slot)), "Duplicate")

        -- The slot holds its own slices; a slice of the profile is refused there.
        expect.equal(store.read(slot, game.build), { blocks = 0 })
        expect.equal(store.read(slot, game.coins), nil)
        expect.equal(store.read(PLAYER, game.build), nil)
        expect.equal(
            reasonOf(game.coins.update(slot, function(data)
                return { balance = data.balance + 1 }
            end)),
            "WrongKind"
        )
        expect.equal(
            reasonOf(game.build.update(PLAYER, function(data)
                return { blocks = data.blocks + 1 }
            end)),
            "WrongKind"
        )
        expect.equal(
            reasonOf(game.build.update(slot, function(data)
                return { blocks = data.blocks + 4 }
            end)),
            "ok"
        )
        expect.equal(store.saveAsync(slot), "Saved")
        local stored = asTable(game.storedKey(slot))
        expect.equal(if stored ~= nil then stored.data else nil, { build = { blocks = 4 } })
    end)

    spec.test(
        "loadAsync of a slot needs its profile here and a ready entry; a tool's quiet load does not",
        function(expect)
            local world = createMemoryWorld()
            local game = createRecordsGame(world, "job-a")
            local store = game.store
            local slot = game.slot(PLAYER, "1")
            expect.equal(reasonOf(store.loadAsync(slot)), "NotLoaded")
            expect.truthy(store.loadAsync(PLAYER).ok)
            expect.equal(reasonOf(store.loadAsync(slot)), "NotListed")
            expect.truthy(store.createRecordAsync(slot).ok)
            expect.equal(store.releaseAsync(assert(store.sessionOf(slot))), "Saved")
            expect.equal(reasonOf(store.loadAsync(slot)), "ok", "listed: it loads")

            local tool = createRecordsGame(world, "job-tool")
            local other = game.slot(PLAYER, "2")
            expect.equal(reasonOf(tool.store.loadAsync(other, nil, "quiet")), "ok", "no check for a tool")
        end
    )

    spec.test("a kind the game did not declare is refused, at the call and at the slice", function(expect)
        local world = createMemoryWorld()
        local message = expect.fails(function()
            createRecordsGame(world, "job-b", { slot = {} })
        end, "a slice of a kind the instance does not declare")
        expect.truthy(string.find(message, "member", 1, true) ~= nil, message)
        expect.fails(function()
            createStore({
                services = world.server("job-c"),
                storeName = "spec",
                kinds = { guild = {} },
            })
        end, "a kind the core does not know")

        local store = createStore({
            services = world.server("job-a"),
            storeName = "spec",
            kinds = { slot = {} },
        })
        store.slice({ key = "build", default = { blocks = 0 }, kind = "slot" })
        expect.truthy(store.loadAsync(PLAYER).ok)
        local member = store.idOf({ kind = "member", userId = PLAYER, world = WORLD })
        expect.equal(reasonOf(store.createRecordAsync(member)), "WrongKind")
        expect.equal(reasonOf(store.loadAsync(member)), "WrongKind")
        expect.equal(reasonOf(store.deleteRecordAsync(member)), "WrongKind")
        expect.equal(reasonOf(store.createRecordAsync(PLAYER)), "WrongKind", "a profile is not created")
    end)

    spec.test("two slots are two sessions with their own locks, and the bound refuses a third", function(expect)
        local world = createMemoryWorld()
        local game = createRecordsGame(world, "job-a")
        local store = game.store
        expect.truthy(store.loadAsync(PLAYER).ok)
        local one, two = game.slot(PLAYER, "1"), game.slot(PLAYER, "2")
        local first, second = store.createRecordAsync(one), store.createRecordAsync(two)
        expect.truthy(first.ok and second.ok)
        if first.ok and second.ok then
            expect.truthy(first.value.sessionId ~= second.value.sessionId, "two sessions")
        end
        expect.equal(reasonOf(store.createRecordAsync(game.slot(PLAYER, "3"))), "TooMany")
        local nameOne, nameTwo = store.nameOf(one), store.nameOf(two)
        expect.equal(nameOne.store, nameTwo.store, "one store per player")
        expect.truthy(nameOne.key ~= nameTwo.key, "a key per slot")
        expect.equal(store.releaseAsync(assert(store.sessionOf(one))), "Saved")
        expect.truthy(store.sessionOf(two) ~= nil, "releasing one slot leaves the other held")
    end)

    spec.test("a member record lists the player in its world first, and is a record apart from it", function(expect)
        local world = createMemoryWorld()
        local game = createRecordsGame(world, "job-a")
        local store = game.store
        local member = game.member(PLAYER, WORLD)
        expect.truthy(store.loadAsync(PLAYER).ok)
        expect.equal(reasonOf(store.createRecordAsync(member)), "NotLoaded", "the world is not held here")
        expect.equal(stateIn(game.storedZone(PLAYER, "index"), "wplot-17"), "absent", "nothing was written")
        expect.truthy(store.loadAsync(WORLD).ok)

        expect.truthy(store.createRecordAsync(member).ok)
        expect.equal(stateIn(game.storedZone(WORLD, "members"), "1234567890"), "creating", "saved first")
        expect.equal(store.listMembers(WORLD), { { userId = PLAYER, state = "ready" } })
        expect.equal(store.saveAsync(WORLD), "Saved")
        expect.equal(stateIn(game.storedZone(WORLD, "members"), "1234567890"), "ready")
        expect.truthy(store.nameOf(member).store ~= store.nameOf(WORLD).store, "two records")
        expect.equal(store.read(member, game.plot), { score = 0 })
        expect.equal(store.read(WORLD, game.plot), nil, "the world does not hold a member's slice")
    end)

    spec.test("a crash after the members of the world: the stale member leaves at a later load", function(expect)
        local world = createMemoryWorld()
        local game = createRecordsGame(world, "job-a")
        local store = game.store
        local member = game.member(PLAYER, WORLD)
        expect.truthy(store.loadAsync(PLAYER).ok and store.loadAsync(WORLD).ok)
        world.failNext("UpdateAsync", "u1234567890", "before")
        expect.equal(reasonOf(store.createRecordAsync(member)), "SaveUnknown", "the index did not land")
        world.stop("job-a")
        expect.equal(stateIn(game.storedZone(WORLD, "members"), "1234567890"), "creating")

        -- Within the stale time the member stays: a creation may still be on its way.
        world.advance(40)
        local second = createRecordsGame(world, "job-b")
        local loading = second.start(function()
            return second.store.loadAsync(WORLD).ok
        end)
        world.advance(100)
        expect.truthy(loading(), "loaded after the takeover")
        expect.equal(second.store.listMembers(WORLD), { { userId = PLAYER, state = "creating" } })
        expect.equal(second.store.releaseAsync(assert(second.store.sessionOf(WORLD))), "Saved")
        world.advance(600)
        local third = createRecordsGame(world, "job-c")
        local again = third.start(function()
            return third.store.loadAsync(WORLD).ok
        end)
        world.advance(100)
        expect.truthy(again(), "loaded after the takeover")
        expect.equal(third.store.listMembers(WORLD), {}, "absent key, past the stale time")
        expect.equal(game.storedKey(member), nil)
    end)

    spec.test("a crash after the index entry: the next load of the profile drops it", function(expect)
        local world = createMemoryWorld()
        local game = createRecordsGame(world, "job-a")
        local store = game.store
        local slot = game.slot(PLAYER, "1")
        expect.truthy(store.loadAsync(PLAYER).ok)
        world.failNext("UpdateAsync", "s1", "before")
        local created = game.start(function()
            return store.createRecordAsync(slot)
        end)
        expect.equal(created(), nil, "the first load of the key failed and waits to try again")
        world.stop("job-a")
        expect.equal(stateIn(game.storedZone(PLAYER, "index"), "s1"), "creating")
        expect.equal(game.storedKey(slot), nil)

        world.advance(40)
        local second = createRecordsGame(world, "job-b")
        local loading = second.start(function()
            return second.store.loadAsync(PLAYER).ok
        end)
        world.advance(100)
        expect.truthy(loading(), "loaded after the takeover")
        expect.equal(second.store.listRecords(PLAYER), {}, "no key: the entry left")
        expect.equal(repairs(world), { "Dropped" }, "the repair is an event of the log")
        expect.equal(world.counts["records.repaired"], 1)
        expect.equal(second.store.saveAsync(PLAYER), "Saved")
        expect.equal(game.storedZone(PLAYER, "index"), nil)
    end)

    spec.test("a crash after the key: the next loads make the entry and the member ready", function(expect)
        local world = createMemoryWorld()
        local game = createRecordsGame(world, "job-a")
        local store = game.store
        local member = game.member(PLAYER, WORLD)
        expect.truthy(store.loadAsync(PLAYER).ok and store.loadAsync(WORLD).ok)
        expect.truthy(store.createRecordAsync(member).ok)
        -- Nothing saved the "ready" states before the crash.
        world.stop("job-a")
        expect.equal(stateIn(game.storedZone(PLAYER, "index"), "wplot-17"), "creating")
        expect.equal(stateIn(game.storedZone(WORLD, "members"), "1234567890"), "creating")

        world.advance(40)
        local second = createRecordsGame(world, "job-b")
        local loading = second.start(function()
            return second.store.loadAsync(PLAYER).ok and second.store.loadAsync(WORLD).ok
        end)
        world.advance(100)
        expect.truthy(loading(), "loaded after the takeover")
        expect.equal(second.store.listRecords(PLAYER)[1].state, "ready")
        expect.equal(second.store.listMembers(WORLD), { { userId = PLAYER, state = "ready" } })
        expect.equal(repairs(world), { "Ready", "Ready" }, "the index entry and the member")
        expect.equal(world.counts["records.repaired"], 2)
        local member2 = second.start(function()
            return second.store.loadAsync(member).ok
        end)
        world.advance(60)
        expect.truthy(member2(), "listed and ready: it loads, once the dead holder's lease is over")
    end)

    spec.test("the release of a profile releases its slots first, and a teleport saves them", function(expect)
        local world = createMemoryWorld()
        local game = createRecordsGame(world, "job-a")
        local store = game.store
        local slot = game.slot(PLAYER, "1")
        expect.truthy(store.loadAsync(PLAYER).ok)
        expect.truthy(store.createRecordAsync(slot).ok)
        expect.equal(store.releaseAsync(assert(store.sessionOf(PLAYER))), "Saved")
        expect.equal(store.sessionOf(slot), nil, "the slot went first")
        local owner = asTable(metaOf(game.storedKey(slot)).owner)
        expect.equal(if owner ~= nil then owner.sessionId else "?", nil, "and its lock with it")

        expect.truthy(store.loadAsync(PLAYER).ok and store.loadAsync(slot).ok)
        local sent = false
        local teleported = store.teleportAsync(PLAYER, function()
            sent = true
        end)
        expect.equal(reasonOf(teleported), "ok")
        expect.truthy(sent and store.sessionOf(slot) == nil, "the slot was released before the send")
    end)
end
