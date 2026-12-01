-- What a view makes of the stored record (requirement A17, design 29.1), through `viewAsync`: the
-- refusals of a load, an absent key that is not passed off as defaults, migrations run on a copy
-- and never saved, and values that are frozen and typed by their slice.
local ControlTypes = require("../control/ControlTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local RecordFormat = require("../record/RecordFormat")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local asTable = require("../../libraries/asTable")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createPlayerData = require("../store/createPlayerData")

type Coins = { balance: number }

local USER = 1234567890
local STORE, KEY = "spec.player.test.v1", "u1234567890"

-- A record of the session mode as a save leaves it.
local function storedRecord(coins: unknown, migrations: { string }, holder: string?): { [string]: unknown }
    return {
        format = RecordFormat.FORMAT,
        data = { coins = coins },
        meta = { owner = { sessionId = holder, epoch = 3, renewCount = 2 }, migrations = migrations },
    }
end

-- An instance that only views, with a coins slice whose one migration doubles the balance.
local function startViewer(
    world: TestingTypes.MemoryWorld,
    mode: ControlTypes.Mode?
): (PlayerDataTypes.PlayerData, PlayerDataTypes.Slice<Coins>)
    local playerData = createPlayerData(world.server("job-view"), {
        game = "spec",
        dataVersion = 1,
        environment = "test",
        mode = mode,
    })
    local empty: Coins = { balance = 0 }
    local coins = playerData.slice({
        key = "coins",
        default = empty,
        migrations = {
            {
                name = "double",
                up = function(old: unknown): unknown
                    local fields = asTable(old)
                    local before = if fields ~= nil then fields.balance else nil
                    return { balance = if type(before) == "number" then before * 2 else 0 }
                end,
            },
        },
    })
    return playerData, coins
end

local function reasonOf(result: PlayerDataTypes.Result<PlayerDataTypes.View>): string
    return if result.ok then "ok" else result.reason
end

return function(spec: SpecTypes.Spec)
    spec.test("an absent key is a view that does not exist, never the defaults", function(expect)
        local world = createMemoryWorld()
        local viewer, coins = startViewer(world)
        local viewed = viewer.viewAsync(USER)
        expect.truthy(viewed.ok)
        if viewed.ok then
            expect.equal(viewed.value.exists, false)
            expect.equal(viewed.value.held, false)
            expect.equal(viewed.value.read(coins), nil, "no default passed off as data")
        end
        expect.equal(world.stored(STORE, KEY), nil, "and nothing was created")
    end)

    spec.test("migrations run on a copy: the view is migrated, the key is not", function(expect)
        local world = createMemoryWorld()
        world.put(STORE, KEY, storedRecord({ balance = 4 }, {}, nil))
        local before = world.stored(STORE, KEY)
        local viewer, coins = startViewer(world)
        local viewed = viewer.viewAsync(USER)
        expect.truthy(viewed.ok)
        if viewed.ok then
            local value = viewed.value.read(coins)
            expect.equal(value, { balance = 8 }, "decoded and migrated as a load would")
            expect.truthy(value ~= nil and table.isfrozen(value), "frozen")
            expect.fails(function()
                if value ~= nil then
                    value.balance = 1
                end
            end, "a change in place raises")
        end
        expect.equal(world.stored(STORE, KEY), before, "the migration is never saved")
        local listed = storedRecord({ balance = 4 }, { "coins/double" }, "job-a#1")
        world.put("spec.player.test.v1", "u1", listed)
        local done = viewer.viewAsync(1)
        local value = if done.ok then done.value.read(coins) else nil
        expect.equal(value, { balance = 4 }, "a migration the record lists is not run again")
        expect.equal(if done.ok then done.value.held else nil, true, "held by the session it names")
    end)

    spec.test("a view refuses what a load refuses, with the same reasons", function(expect)
        local world = createMemoryWorld()
        local viewer = startViewer(world)
        world.put(STORE, "u1", storedRecord({ balance = 1 }, { "coins/fromNewerBuild" }, nil))
        expect.equal(reasonOf(viewer.viewAsync(1)), "NewerData", "a migration this build does not know")
        local newer = storedRecord({ balance = 1 }, {}, nil)
        newer.format = RecordFormat.FORMAT + 1
        world.put(STORE, "u2", newer)
        expect.equal(reasonOf(viewer.viewAsync(2)), "NewerData", "a newer format")
        world.put(STORE, "u3", "not a record")
        expect.equal(reasonOf(viewer.viewAsync(3)), "Corrupt")
        world.put(STORE, "u4", storedRecord({ balance = "many" }, { "coins/double" }, nil))
        expect.equal(reasonOf(viewer.viewAsync(4)), "Corrupt", "a slice its validator refuses")
        local erased = storedRecord({ balance = 1 }, {}, nil)
        local meta = asTable(erased.meta)
        if meta ~= nil then
            meta.erased = 1800000000
        end
        world.put(STORE, "u5", erased)
        expect.equal(reasonOf(viewer.viewAsync(5)), "Erased")
        expect.equal(world.stored(STORE, "u5"), erased, "nothing was quarantined or written")
    end)

    spec.test("an unlocked instance refuses a record of the session mode, as its load does", function(expect)
        local world = createMemoryWorld()
        world.put(STORE, KEY, storedRecord({ balance = 2 }, {}, "job-a#1"))
        local viewer = startViewer(world, "unlocked")
        expect.equal(reasonOf(viewer.viewAsync(USER)), "OtherMode")
    end)

    spec.test("a slice another instance declares cannot be read from a view", function(expect)
        local world = createMemoryWorld()
        world.put(STORE, KEY, storedRecord({ balance = 2 }, { "coins/double" }, nil))
        local viewer = startViewer(world)
        local other = createPlayerData(createMemoryWorld().server("job-other"), { game = "spec", dataVersion = 1 })
        local gems = other.slice({ key = "gems", default = { count = 0 } })
        local viewed = viewer.viewAsync(USER)
        expect.truthy(viewed.ok)
        if viewed.ok then
            local view = viewed.value
            expect.fails(function()
                view.read(gems)
            end)
        end
    end)
end
