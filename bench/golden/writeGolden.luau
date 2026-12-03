-- The golden cases of this version (requirement A35), each played on a new memory world by the
-- golden build (`declareGolden`), with its keys as the data store holds them after and what a
-- load must read from them: a released record of several slices, one a crashed server left held,
-- one an older build wrote before the migration of `level`, and a profile with a slot and a world
-- with a member record. `lune run golden -- --write` writes them to `bench/golden/records/`.
local GoldenFormat = require("./GoldenFormat")
local GoldenTypes = require("./GoldenTypes")
local KuraTypes = require("../../src/KuraTypes")
local TestingTypes = require("../../src/testing/TestingTypes")
local createMemoryWorld = require("../../src/testing/createMemoryWorld")
local declareGolden = require("./declareGolden")
local deepCopy = require("../../src/libraries/deepCopy")
local encodeSnapshot = require("../../src/testing/encodeSnapshot")

local PLAYER = GoldenFormat.PLAYER

local function keysOf(
    world: TestingTypes.MemoryWorld,
    golden: GoldenTypes.Golden,
    ids: { KuraTypes.Id }
): { GoldenTypes.Key }
    local keys: { GoldenTypes.Key } = {}
    for _, id in ids do
        local name = golden.store.nameOf(id)
        table.insert(
            keys,
            { store = name.store, key = name.key, value = encodeSnapshot(world.stored(name.store, name.key)) }
        )
    end
    return keys
end

local function read(id: KuraTypes.Id, slice: string, value: unknown): GoldenTypes.Read
    return { id = tostring(id), slice = slice, value = deepCopy(value) }
end

-- The changes of a played record: coins earned, an item bought and the starter sold, settings
-- changed, a level reached, a badge whose image is stored as bytes.
local function play(golden: GoldenTypes.Golden): { GoldenTypes.Read }
    local store = golden.store
    assert(store.loadAsync(PLAYER).ok, "the golden player loads")
    golden.coins.update(PLAYER, function(_: GoldenTypes.Coins): GoldenTypes.Coins?
        return { balance = 120 }
    end)
    golden.bag.update(PLAYER, function(_: GoldenTypes.Bag): GoldenTypes.Bag?
        return { owned = { sword = true }, items = { "potion", "map" } }
    end)
    golden.settings.update(PLAYER, function(_: GoldenTypes.Settings): GoldenTypes.Settings?
        return { music = false, volume = 2 }
    end)
    golden.badge.update(PLAYER, function(_: GoldenTypes.Badge): GoldenTypes.Badge?
        return { stars = 3, image = "png" }
    end)
    return {
        read(PLAYER, "coins", store.read(PLAYER, golden.coins)),
        read(PLAYER, "bag", store.read(PLAYER, golden.bag)),
        read(PLAYER, "settings", store.read(PLAYER, golden.settings)),
        read(PLAYER, "badge", store.read(PLAYER, golden.badge)),
    }
end

local function writeGolden(): { GoldenTypes.Case }
    local cases: { GoldenTypes.Case } = {}
    local function add(case: GoldenTypes.Case)
        table.insert(cases, case)
    end

    local world = createMemoryWorld()
    local golden = declareGolden(world, "job-a", false)
    local reads = play(golden)
    assert(golden.store.releaseAsync((assert(golden.store.sessionOf(PLAYER), "held"))) == "Saved", "released")
    add({
        name = "released",
        about = "a record of several slices (valuables, a dictionary of items with one sold, reconcile, a serializer), released",
        keys = keysOf(world, golden, { PLAYER }),
        reads = reads,
        listed = {},
        members = {},
    })

    world = createMemoryWorld()
    golden = declareGolden(world, "job-a", false)
    reads = play(golden)
    assert(golden.store.saveAsync(PLAYER) == "Saved", "saved")
    world.stop("job-a")
    add({
        name = "held",
        about = "the same record saved by a server that then crashed: its session is still held in the key",
        keys = keysOf(world, golden, { PLAYER }),
        reads = reads,
        listed = {},
        members = {},
    })

    world = createMemoryWorld()
    golden = declareGolden(world, "job-a", true)
    local legacyLevel = assert(golden.legacyLevel, "the legacy build declares the old level")
    assert(golden.store.loadAsync(PLAYER).ok, "the legacy player loads")
    legacyLevel.update(PLAYER, function(_: number): number?
        return 7
    end)
    assert(golden.store.releaseAsync((assert(golden.store.sessionOf(PLAYER), "held"))) == "Saved", "released")
    add({
        name = "migration",
        about = "written by the build before the migration of level, which stored it as a bare number",
        keys = keysOf(world, golden, { PLAYER }),
        reads = { read(PLAYER, "level", { level = 7 }) },
        listed = {},
        members = {},
    })

    world = createMemoryWorld()
    golden = declareGolden(world, "job-a", false)
    local store = golden.store
    local slot = store.idOf({ kind = "slot", userId = PLAYER, slot = "1" })
    local worldId = GoldenFormat.WORLD
    local member = store.idOf({ kind = "member", userId = PLAYER, world = worldId })
    assert(store.loadAsync(PLAYER).ok and store.loadAsync(worldId).ok, "the profile and the world load")
    assert(store.createRecordAsync(slot).ok and store.createRecordAsync(member).ok, "a slot and a member")
    golden.build.update(slot, function(_: GoldenTypes.Build): GoldenTypes.Build?
        return { blocks = 12 }
    end)
    golden.plot.update(member, function(_: GoldenTypes.Plot): GoldenTypes.Plot?
        return { score = 30 }
    end)
    for _, id in { slot, member, worldId, PLAYER } do
        assert(store.releaseAsync((assert(store.sessionOf(id), "held"))) == "Saved", `{id} released`)
    end
    add({
        name = "records",
        about = "a profile with a slot, and a world with the player's member record, all released",
        keys = keysOf(world, golden, { PLAYER, slot, worldId, member }),
        reads = { read(slot, "build", { blocks = 12 }), read(member, "plot", { score = 30 }) },
        listed = { tostring(slot) },
        members = { PLAYER },
    })
    return cases
end

return writeGolden
