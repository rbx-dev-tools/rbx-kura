-- A record migration through an instance, on the simulated services (requirement S6): the rename
-- reaches the key in the save that stores its result, the old key leaves in that same write, a
-- second load runs nothing, and a server of the older build refuses the record without writing.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local asTable = require("../../libraries/asTable")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createPlayerData = require("../store/createPlayerData")

local USER_ID = 1234567890
local STORE, KEY = "spec.player.test.v1", "u1234567890"

type Pets = { string }

local function instance(
    world: TestingTypes.MemoryWorld,
    jobId: string,
    renamed: boolean
): (PlayerDataTypes.PlayerData, PlayerDataTypes.Slice<Pets>)
    local playerData = createPlayerData(world.server(jobId), { game = "spec", dataVersion = 1, environment = "test" })
    local none: Pets = {}
    local pets = playerData.slice({ key = if renamed then "companions" else "pets", default = none })
    if renamed then
        playerData.recordMigration({
            name = "rename-pets",
            reads = { "pets" },
            writes = { "companions" },
            up = function(given: { [string]: unknown }): { [string]: unknown }
                return { companions = given.pets }
            end,
        })
    end
    return playerData, pets
end

local function storedField(world: TestingTypes.MemoryWorld, part: string): { [unknown]: unknown }
    local record = asTable(world.stored(STORE, KEY))
    return (if record then asTable(record[part]) else nil) or {}
end

-- Whether the stored record lists that migration.
local function lists(world: TestingTypes.MemoryWorld, name: string): boolean
    local migrations: { [unknown]: unknown } = asTable(storedField(world, "meta").migrations) or {}
    for _, listed in migrations do
        if listed == name then
            return true
        end
    end
    return false
end

return function(spec: SpecTypes.Spec)
    spec.test("a rename reaches the key in one write, and a second load runs nothing", function(expect)
        local world = createMemoryWorld()
        world.put(STORE, KEY, {
            format = 1,
            data = { pets = { "cat", "dog" } },
            meta = { owner = { epoch = 1, renewCount = 3 }, migrations = {} },
        })
        local renamed = instance(world, "job-b", true)
        local loaded = renamed.loadAsync(USER_ID)
        expect.truthy(loaded.ok)
        expect.equal(storedField(world, "data").pets, { "cat", "dog" }, "write 1 never writes data")
        expect.equal(renamed.saveAsync(USER_ID), "Saved")
        local data = storedField(world, "data")
        expect.equal(data.companions, { "cat", "dog" })
        expect.equal(data.pets, nil, "the old key left in the same write")
        expect.truthy(lists(world, "pets/@rename-pets"))
        expect.truthy(lists(world, "companions/@rename-pets"))
        if loaded.ok then
            expect.equal(renamed.releaseAsync(loaded.value), "Saved")
        end

        local again, companions = instance(world, "job-c", true)
        expect.truthy(again.loadAsync(USER_ID).ok)
        expect.equal(again.read(USER_ID, companions), { "cat", "dog" })
    end)

    spec.test("a server of the older build refuses the renamed record and writes nothing", function(expect)
        local world = createMemoryWorld()
        world.put(STORE, KEY, {
            format = 1,
            data = { pets = { "cat" } },
            meta = { owner = { epoch = 1, renewCount = 0 }, migrations = {} },
        })
        local renamed = instance(world, "job-b", true)
        local loaded = renamed.loadAsync(USER_ID)
        if loaded.ok then
            renamed.releaseAsync(loaded.value)
        end
        local before = world.stored(STORE, KEY)

        local older = instance(world, "job-a", false)
        local refused = older.loadAsync(USER_ID)
        expect.equal(refused.ok, false)
        expect.equal(if refused.ok then nil else refused.reason, "NewerData")
        expect.equal(world.stored(STORE, KEY), before, "nothing written, no lock taken")
    end)

    spec.test("a slice the record never had is not an error: the migration is listed as done", function(expect)
        local world = createMemoryWorld()
        local renamed = instance(world, "job-b", true)
        expect.truthy(renamed.loadAsync(USER_ID).ok)
        expect.equal(renamed.saveAsync(USER_ID), "Saved")
        expect.truthy(lists(world, "companions/@rename-pets"))
        local older = instance(world, "job-a", false)
        expect.equal(older.loadAsync(USER_ID).ok, false, "a new player's record is newer data to the old build too")
    end)
end
