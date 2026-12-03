-- Requirement N8, the deletion of a slot and of a member record: the entry "deleting" saved
-- first, the fence that ends a session elsewhere ("NotOwned"), the key removed, the members and
-- the index cleaned; refused with value on its way; and a crash after each step followed by a new
-- load of the profile that finishes it.
local KuraTypes = require("../../KuraTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local answerReason = require("../../../bench/libraries/answerReason")
local asTable = require("../../libraries/asTable")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createRecordsGame = require("../../testing/createRecordsGame")
local hostOf = require("../store/hostOf")

local PLAYER = 1234567890
local WORLD = "plot-17"

local function reasonOf(result: unknown): string
    return answerReason(result, "running")
end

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
    spec.test("a member record is fenced, removed, and leaves its world and the index", function(expect)
        local world = createMemoryWorld()
        local game = createRecordsGame(world, "job-a")
        local store = game.store
        local member = game.member(PLAYER, WORLD)
        expect.truthy(store.loadAsync(PLAYER).ok and store.loadAsync(WORLD).ok)
        expect.truthy(store.createRecordAsync(member).ok)
        expect.equal(reasonOf(store.deleteRecordAsync(game.slot(PLAYER, "9"))), "NotListed")

        expect.equal(reasonOf(store.deleteRecordAsync(member)), "ok")
        expect.equal(game.storedKey(member), nil, "the key is gone")
        expect.equal(store.sessionOf(member), nil)
        expect.equal(store.listRecords(PLAYER), {})
        expect.equal(store.listMembers(WORLD), {})
        expect.equal(store.saveAsync(PLAYER), "Saved")
        expect.equal(store.saveAsync(WORLD), "Saved")
        expect.equal(game.storedZone(PLAYER, "index"), nil)
        expect.equal(game.storedZone(WORLD, "members"), nil)
        -- The same slot or world can be had again, from nothing.
        expect.truthy(store.createRecordAsync(member).ok)
        expect.equal(store.read(member, game.plot), { score = 0 })
    end)

    spec.test("a record with value on its way refuses its deletion, held here or not", function(expect)
        local world = createMemoryWorld()
        local game = createRecordsGame(world, "job-a")
        local store = game.store
        local slot = game.slot(PLAYER, "1")
        expect.truthy(store.loadAsync(PLAYER).ok)
        local created = store.createRecordAsync(slot)
        expect.truthy(created.ok)
        if not created.ok then
            return
        end
        hostOf(store).setZone(created.value, "outbox", { gift = { to = "player/u1234567891" } })
        expect.equal(reasonOf(store.deleteRecordAsync(slot)), "Busy", "an outbox entry in memory")
        expect.equal(stateIn(game.storedZone(PLAYER, "index"), "s1"), "creating", "nothing was marked")

        -- Released, then an outbox entry in the key, as a module that wrote it left it.
        expect.equal(store.releaseAsync(created.value), "Saved")
        local name = store.nameOf(slot)
        local stored = asTable(world.stored(name.store, name.key))
        local meta = if stored ~= nil then asTable(stored.meta) else nil
        if stored == nil or meta == nil then
            error("the slot was written")
        end
        meta.outbox = { gift = { to = "player/u1234567891" } }
        world.put(name.store, name.key, stored)
        expect.equal(reasonOf(store.deleteRecordAsync(slot)), "Busy", "an outbox entry in the key")
        expect.truthy(game.storedKey(slot) ~= nil, "the key stays")
        expect.equal(store.listRecords(PLAYER)[1].state, "deleting", "the deletion waits for the value")
    end)

    spec.test("a session that still held a deleted record gets NotOwned at its next save", function(expect)
        local world = createMemoryWorld()
        local first = createRecordsGame(world, "job-a")
        local slot = first.slot(PLAYER, "1")
        expect.truthy(first.store.loadAsync(PLAYER).ok)
        expect.truthy(first.store.createRecordAsync(slot).ok)
        expect.equal(first.store.saveAsync(PLAYER), "Saved")
        local lost = 0
        first.store.signals.sessionLost.connect(function(id: KuraTypes.Id)
            if id == slot then
                lost += 1
            end
        end)
        -- The first server stops answering; the player is served elsewhere and deletes the slot.
        world.freeze("job-a")
        local second = createRecordsGame(world, "job-b")
        local loaded = second.start(function()
            return second.store.loadAsync(PLAYER)
        end)
        world.advance(60)
        expect.equal(reasonOf(loaded()), "ok", "the profile was taken over")
        local deleted = second.start(function()
            return second.store.deleteRecordAsync(slot)
        end)
        world.advance(60)
        expect.equal(reasonOf(deleted()), "ok", "the slot was taken over by a quiet load, fenced, removed")
        expect.equal(first.storedKey(slot), nil)

        world.thaw("job-a")
        world.advance(15)
        expect.equal(lost, 1, "the old holder's save found the record gone")
        expect.equal(first.storedKey(slot), nil, "and wrote nothing back")
    end)

    spec.test("a crash after the entry is marked: the next load of the profile finishes it", function(expect)
        local world = createMemoryWorld()
        local game = createRecordsGame(world, "job-a")
        local store = game.store
        local slot = game.slot(PLAYER, "1")
        expect.truthy(store.loadAsync(PLAYER).ok)
        expect.truthy(store.createRecordAsync(slot).ok)
        expect.equal(store.releaseAsync(assert(store.sessionOf(slot))), "Saved")
        world.failNext("UpdateAsync", "s1", "before")
        expect.equal(reasonOf(store.deleteRecordAsync(slot)), "SaveFailed", "the fence did not land")
        world.stop("job-a")
        expect.equal(stateIn(game.storedZone(PLAYER, "index"), "s1"), "deleting")
        expect.truthy(game.storedKey(slot) ~= nil)

        world.advance(40)
        local second = createRecordsGame(world, "job-b")
        local loading = second.start(function()
            return second.store.loadAsync(PLAYER).ok
        end)
        world.advance(100)
        expect.truthy(loading(), "loaded after the takeover")
        expect.equal(game.storedKey(slot), nil, "fenced and removed")
        expect.equal(second.store.listRecords(PLAYER), {})
        expect.equal(world.counts["records.repaired"], 1, "the finished deletion is counted")
        expect.equal(second.store.saveAsync(PLAYER), "Saved")
        expect.equal(game.storedZone(PLAYER, "index"), nil)
    end)

    spec.test("a crash after the fence: the key is removed by the next load", function(expect)
        local world = createMemoryWorld()
        local game = createRecordsGame(world, "job-a")
        local store = game.store
        local slot = game.slot(PLAYER, "1")
        expect.truthy(store.loadAsync(PLAYER).ok)
        expect.truthy(store.createRecordAsync(slot).ok)
        world.failNext("RemoveAsync", "s1", "before")
        expect.equal(reasonOf(store.deleteRecordAsync(slot)), "SaveFailed", "the removal did not land")
        world.stop("job-a")
        local fenced = metaOf(game.storedKey(slot))
        expect.truthy(type(fenced.erased) == "number", "the key holds the mark")

        local tool = createRecordsGame(world, "job-tool")
        expect.equal(reasonOf(tool.store.loadAsync(slot, nil, "quiet")), "Erased", "fenced for a tool too")
        world.advance(40)
        local second = createRecordsGame(world, "job-b")
        local loading = second.start(function()
            return second.store.loadAsync(PLAYER).ok
        end)
        world.advance(100)
        expect.truthy(loading(), "loaded after the takeover")
        expect.equal(game.storedKey(slot), nil)
        expect.equal(second.store.listRecords(PLAYER), {})
    end)

    spec.test("a crash after the removal: the next load drops the entry", function(expect)
        local world = createMemoryWorld()
        local game = createRecordsGame(world, "job-a")
        local store = game.store
        local member = game.member(PLAYER, WORLD)
        expect.truthy(store.loadAsync(PLAYER).ok and store.loadAsync(WORLD).ok)
        expect.truthy(store.createRecordAsync(member).ok)
        expect.equal(store.saveAsync(WORLD), "Saved")
        expect.equal(reasonOf(store.deleteRecordAsync(member)), "ok")
        -- Neither the index nor the members were saved since.
        world.stop("job-a")
        expect.equal(stateIn(game.storedZone(PLAYER, "index"), "wplot-17"), "deleting")
        expect.equal(stateIn(game.storedZone(WORLD, "members"), "1234567890"), "ready")

        world.advance(40)
        local second = createRecordsGame(world, "job-b")
        local loading = second.start(function()
            return second.store.loadAsync(WORLD).ok and second.store.loadAsync(PLAYER).ok
        end)
        world.advance(100)
        expect.truthy(loading(), "loaded after the takeover")
        expect.equal(second.store.listRecords(PLAYER), {}, "absent key: the deletion is done")
        expect.equal(second.store.listMembers(WORLD), {}, "and the world, held here, lost the member")
    end)
end
