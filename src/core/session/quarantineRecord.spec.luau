-- Requirement I4, design 32.4: a load refused as `Corrupt` copies the raw value once to the
-- quarantine key of the record and fires `corrupt` once, a retried load writes no second copy, the
-- record's own key is never written, and an admin reads the copy, restores a fixed record or
-- erases it.
local KuraTypes = require("../../KuraTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local answerReason = require("../../../bench/libraries/answerReason")
local asTable = require("../../libraries/asTable")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")

local STORE, KEY = "spec", "u1234567890"
local QUARANTINE = "spec.quarantine"
local USER_ID = 1234567890

local function reasonOf(result: unknown): string
    return answerReason(result, "none")
end

-- The corrupt events of an instance, as "<id> <detail> [copy]", or "[no copy]" when the quarantine
-- key does not hold the raw value.
local function listen(game: createCoinsGame.CoinsGame): { string }
    local fired: { string } = {}
    game.store.signals.corrupt.connect(function(id: KuraTypes.Id, detail: string, quarantined: boolean)
        table.insert(fired, `{id} {detail} {if quarantined then "[copy]" else "[no copy]"}`)
    end)
    return fired
end

-- A record of the coins game holding 5 coins, released, and a copy of it with a table in its
-- slice with mixed keys, a stored form the load refuses as `Corrupt` (I6).
local function storeRecords(world: TestingTypes.MemoryWorld): (unknown, unknown)
    local game = createCoinsGame(world, "job-setup")
    local loaded = game.store.loadAsync(USER_ID)
    assert(loaded.ok, "the setup loads")
    game.store.apply(USER_ID, game.earn, 5)
    game.store.releaseAsync(loaded.value)
    local good = world.stored(STORE, KEY)
    local bad = world.stored(STORE, KEY)
    local fields = asTable(bad)
    local data = if fields ~= nil then asTable(fields.data) else nil
    assert(data ~= nil, "the setup wrote a record")
    data.coins = { balance = 5, name = "\xff" }
    world.put(STORE, KEY, bad)
    return good, bad
end

-- What tells two values apart here, as a string, since the deep equality of the specs refuses a
-- string that is not UTF-8: the time and server of a quarantine copy.
local function stampOf(value: unknown): string
    local fields: { [unknown]: unknown } = asTable(value) or {}
    return `{fields.at} {fields.server}`
end

-- The same for a stored record: its last revision, its balance and its corrupt string.
local function recordStamp(value: unknown): string
    local fields: { [unknown]: unknown } = asTable(value) or {}
    local meta: { [unknown]: unknown } = asTable(fields.meta) or {}
    local last: { [unknown]: unknown } = asTable(meta.lastSession) or {}
    local data: { [unknown]: unknown } = asTable(fields.data) or {}
    local coins: { [unknown]: unknown } = asTable(data.coins) or {}
    -- A quarantine copy keeps the string as a buffer of its bytes (`storableBytes`).
    local name = coins.name
    local bytes = if type(name) == "buffer" then buffer.tostring(name) else name
    return `{last.session} {last.revision} {coins.balance} {bytes == "\xff"}`
end

return function(spec: SpecTypes.Spec)
    spec.test("a corrupt load fires corrupt once, copies the raw value and leaves the key", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local fired = listen(game)
        world.put(STORE, KEY, { coins = 12 })
        expect.equal(reasonOf(game.store.loadAsync(USER_ID)), "Corrupt")
        expect.equal(#fired, 1, "one event for one load")
        expect.truthy(string.find(fired[1], "1234567890 ", 1, true) == 1, "the id comes first")
        expect.equal(string.sub(fired[1], -6), "[copy]", "the signal says the copy is in quarantine")
        expect.equal(world.stored(STORE, KEY), { coins = 12 }, "the key is untouched")
        local copy = asTable(world.stored(QUARANTINE, KEY))
        expect.truthy(copy ~= nil, "a copy is in quarantine")
        if copy ~= nil then
            expect.equal(copy.raw, { coins = 12 }, "the raw value, as stored")
            expect.equal(copy.store, STORE)
            expect.equal(copy.key, KEY)
            expect.equal(copy.server, "job-a")
        end
        expect.equal(world.counts["records.corrupt"], 1)
        expect.equal(world.counts["records.quarantined"], 1)
    end)

    spec.test("a load tried again, here or on another server, writes no second copy", function(expect)
        local world = createMemoryWorld()
        storeRecords(world)
        local gameA = createCoinsGame(world, "job-a")
        local firedA = listen(gameA)
        expect.equal(reasonOf(gameA.store.loadAsync(USER_ID)), "Corrupt")
        local first = stampOf(world.stored(QUARANTINE, KEY))
        expect.equal(string.sub(first, -6), " job-a", "copied by the first load")
        world.advance(60)
        expect.equal(reasonOf(gameA.store.loadAsync(USER_ID)), "Corrupt")
        local gameB = createCoinsGame(world, "job-b")
        local firedB = listen(gameB)
        expect.equal(reasonOf(gameB.store.loadAsync(USER_ID)), "Corrupt")
        expect.equal(#firedA, 2, "each refused load fires once")
        expect.equal(#firedB, 1)
        expect.equal(string.sub(firedB[1], -6), "[copy]", "a copy kept from an earlier load is in quarantine too")
        expect.truthy(string.find(firedA[1], 'slice "coins"', 1, true) ~= nil, "the detail names the slice")
        expect.equal(stampOf(world.stored(QUARANTINE, KEY)), first, "the first copy stays as it was")
        expect.equal(world.counts["records.quarantined"], 1, "written once")
        expect.equal(world.counts["records.corrupt"], 3)
        local copy: { [unknown]: unknown } = asTable(world.stored(QUARANTINE, KEY)) or {}
        local stored = recordStamp(world.stored(STORE, KEY))
        expect.equal(stored, recordStamp(copy.raw), "the key is untouched, and the copy holds it")
        expect.equal(string.sub(stored, -7), " 5 true", "the corrupt record as the setup wrote it")
    end)

    spec.test("a copy that fails is warned about, the load still refuses, and the next one copies", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        world.put(STORE, KEY, "not a record")
        local fired = listen(game)
        world.failNext("UpdateAsync", KEY, "before")
        -- The only UpdateAsync on this key name that a corrupt load makes is the copy: write 1
        -- is never sent for a record it refuses.
        expect.equal(reasonOf(game.store.loadAsync(USER_ID)), "Corrupt")
        expect.equal(world.stored(QUARANTINE, KEY), nil, "no copy yet")
        expect.equal(world.counts["records.quarantineFailed"], 1)
        expect.equal(string.sub(fired[1], -9), "[no copy]", "the signal says the copy is not there")
        expect.equal(reasonOf(game.store.loadAsync(USER_ID)), "Corrupt")
        local copy = asTable(world.stored(QUARANTINE, KEY))
        expect.equal(if copy ~= nil then copy.raw else nil, "not a record")
        expect.equal(world.stored(STORE, KEY), "not a record")
    end)

    spec.test("an admin reads the copy and restores a fixed record, which then loads", function(expect)
        local world = createMemoryWorld()
        local good = storeRecords(world)
        local game = createCoinsGame(world, "job-a")
        local none = game.store.readQuarantineAsync(1234567891)
        expect.equal(none, { ok = true, value = nil }, "no copy for a record never refused")
        expect.equal(reasonOf(game.store.loadAsync(USER_ID)), "Corrupt")
        local read = game.store.readQuarantineAsync(USER_ID)
        expect.truthy(read.ok and read.value ~= nil, "the copy is read")
        if read.ok and read.value ~= nil then
            expect.equal(read.value.key, KEY)
            expect.truthy(string.find(read.value.detail, 'slice "coins"', 1, true) ~= nil, "with what is wrong")
            expect.truthy(read.value.version ~= nil, "and the version of the key")
        end

        local refused = game.store.repairCorruptAsync(USER_ID, { coins = 1 })
        expect.equal(if refused.ok then "ok" else refused.reason, "Invalid", "a value that is no record")
        expect.equal(game.store.repairCorruptAsync(USER_ID, good), { ok = true, value = nil })
        expect.equal(world.stored(QUARANTINE, KEY), nil, "the copy is removed")
        expect.equal(world.counts["records.repaired"], 1)
        expect.equal(reasonOf(game.store.loadAsync(USER_ID)), "ok")
        expect.equal(game.balance(USER_ID), 5, "the fixed record is the one loaded")
    end)

    spec.test("a restore never writes over a record that loads", function(expect)
        local world = createMemoryWorld()
        local good = storeRecords(world)
        world.put(STORE, KEY, good)
        local game = createCoinsGame(world, "job-a")
        local refused = game.store.repairCorruptAsync(USER_ID, good)
        expect.equal(if refused.ok then "ok" else refused.reason, "Invalid")
        local absent = game.store.repairCorruptAsync(1234567891, good)
        expect.equal(if absent.ok then "ok" else absent.reason, "Invalid", "nor on an absent key")
        expect.equal(world.stored("spec", "u1234567891"), nil)
    end)

    spec.test("an erasure removes the corrupt record and its copy", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        world.put(STORE, KEY, { coins = 12 })
        expect.equal(reasonOf(game.store.loadAsync(USER_ID)), "Corrupt")
        expect.truthy(world.stored(QUARANTINE, KEY) ~= nil, "copied")
        expect.equal(game.store.eraseAsync(USER_ID), { ok = true, value = nil })
        expect.equal(world.stored(STORE, KEY), nil, "the key is gone")
        expect.equal(world.stored(QUARANTINE, KEY), nil, "and its copy")
    end)
end
