-- What a view makes of the stored record (requirement A17, design 29.1), through `viewAsync`: the
-- refusals of a load, an absent key that is not passed off as defaults, steps run on a copy and
-- never saved, and values that are frozen and typed by their slice. A view decodes a record of
-- format 2 exactly as a load does (design 30.3): `NewerData` from the stored numbers, the codec
-- entry the record names, the steps above the stored version, the seal before the first view.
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

-- A record of the session mode as a save leaves it, `coins` stored at migration version `version`
-- and codec version `codec` (0 omitted, as a save omits it).
local function storedRecord(coins: unknown, version: number, holder: string?, codec: number?): { [string]: unknown }
    local meta: { [string]: unknown } = { owner = { sessionId = holder, epoch = 3, renewCount = 2 } }
    if version > 0 then
        meta.versions = { coins = version }
    end
    if codec ~= nil and codec > 0 then
        meta.codecs = { coins = codec }
    end
    return { format = RecordFormat.FORMAT, data = { coins = coins }, meta = meta }
end

local function double(old: unknown): unknown
    local fields = asTable(old)
    local before = if fields ~= nil then fields.balance else nil
    return { balance = if type(before) == "number" then before * 2 else 0 }
end

-- An instance that only views, with a coins slice whose one step doubles the balance.
local function startViewer(
    world: TestingTypes.MemoryWorld,
    mode: ControlTypes.Mode?
): (PlayerDataTypes.PlayerData, PlayerDataTypes.Slice<Coins>)
    local playerData = createPlayerData({
        services = world.server("job-view"),
        game = "spec",
        dataVersion = 1,
        environment = "test",
        mode = mode,
    })
    local coins = playerData.slice<<Coins>>({
        key = "coins",
        default = { balance = 0 },
        migrations = { { label = "double", up = double } },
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

    spec.test("a record at an older migration version: the steps run on a copy, never saved", function(expect)
        local world = createMemoryWorld()
        world.put(STORE, KEY, storedRecord({ balance = 4 }, 0, nil))
        local before = world.stored(STORE, KEY)
        local viewer, coins = startViewer(world)
        local viewed = viewer.viewAsync(USER)
        expect.truthy(viewed.ok)
        if viewed.ok then
            local value = viewed.value.read(coins)
            expect.equal(value, { balance = 8 }, "decoded and stepped as a load would")
            expect.truthy(value ~= nil and table.isfrozen(value), "frozen")
            expect.fails(function()
                if value ~= nil then
                    value.balance = 1
                end
            end, "a change in place raises")
        end
        expect.equal(world.stored(STORE, KEY), before, "the step is never saved, nor the numbers")
        world.put(STORE, "u1", storedRecord({ balance = 4 }, 1, "job-a#1"))
        local done = viewer.viewAsync(1)
        local value = if done.ok then done.value.read(coins) else nil
        expect.equal(value, { balance = 4 }, "a slice stored at its last version runs no step")
        expect.equal(if done.ok then done.value.held else nil, true, "held by the session it names")
    end)

    spec.test("a record at a newer migration or codec version is NewerData, as a load answers", function(expect)
        local world = createMemoryWorld()
        local viewer = startViewer(world)
        world.put(STORE, "u1", storedRecord({ balance = 1 }, 2, nil))
        expect.equal(reasonOf(viewer.viewAsync(1)), "NewerData", "a step this build does not declare")
        world.put(STORE, "u2", storedRecord({ balance = 1 }, 1, nil, 2))
        expect.equal(reasonOf(viewer.viewAsync(2)), "NewerData", "a codec this build does not declare")
        local loader = createPlayerData({
            services = world.server("job-load"),
            game = "spec",
            dataVersion = 1,
            environment = "test",
        })
        loader.slice<<Coins>>({ key = "coins", default = { balance = 0 }, migrations = { { up = double } } })
        local loaded = loader.loadAsync(1)
        expect.equal(if loaded.ok then "ok" else loaded.reason, "NewerData", "the load answers the same")
    end)

    spec.test("a view decodes each slice with the codec entry its record names", function(expect)
        local world = createMemoryWorld()
        local viewer = createPlayerData({
            services = world.server("job-view"),
            game = "spec",
            dataVersion = 1,
            environment = "test",
        })
        local first: PlayerDataTypes.AnyCodec = {
            encode = function(value: Coins): unknown
                return value.balance
            end,
            decode = function(stored: unknown): Coins
                return { balance = if type(stored) == "number" then stored else -1 }
            end,
        }
        local second: PlayerDataTypes.AnyCodec = {
            encode = function(value: Coins): unknown
                return tostring(value.balance)
            end,
            decode = function(stored: unknown): Coins
                return { balance = if type(stored) == "string" then tonumber(stored) or -1 else -1 }
            end,
        }
        local coins = viewer.slice<<Coins>>({ key = "coins", default = { balance = 0 }, codec = { first, second } })
        world.put(STORE, "u1", storedRecord(7, 0, nil, 1))
        world.put(STORE, "u2", storedRecord("9", 0, nil, 2))
        local one, two = viewer.viewAsync(1), viewer.viewAsync(2)
        expect.equal(if one.ok then one.value.read(coins) else nil, { balance = 7 }, "codec 1")
        expect.equal(if two.ok then two.value.read(coins) else nil, { balance = 9 }, "codec 2")
    end)

    spec.test("the declarations are sealed before the first view, as before the first load", function(expect)
        local world = createMemoryWorld()
        local viewer = createPlayerData({
            services = world.server("job-view"),
            game = "spec",
            dataVersion = 1,
            environment = "test",
        })
        viewer.slice<<Coins>>({
            key = "coins",
            default = { balance = 0 },
            migrations = {
                {
                    reads = { gems = "never" },
                    move = function(old: unknown, _sources: { [string]: unknown }): unknown
                        return old
                    end,
                },
            },
        })
        expect.fails(function()
            viewer.viewAsync(1)
        end, "a move that reads an undeclared slice raises in tests, before any read")
        expect.fails(function()
            viewer.slice<<Coins>>({ key = "late", default = { balance = 0 } })
        end, "and no slice is declared after the seal")
    end)

    spec.test("a view refuses what a load refuses, with the same reasons", function(expect)
        local world = createMemoryWorld()
        local viewer = startViewer(world)
        local newer = storedRecord({ balance = 1 }, 0, nil)
        newer.format = RecordFormat.FORMAT + 1
        world.put(STORE, "u2", newer)
        expect.equal(reasonOf(viewer.viewAsync(2)), "NewerData", "a newer format")
        world.put(STORE, "u3", "not a record")
        expect.equal(reasonOf(viewer.viewAsync(3)), "Corrupt")
        world.put(STORE, "u4", storedRecord({ balance = "many" }, 1, nil))
        expect.equal(reasonOf(viewer.viewAsync(4)), "Corrupt", "a slice its validator refuses")
        local erased = storedRecord({ balance = 1 }, 0, nil)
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
        world.put(STORE, KEY, storedRecord({ balance = 2 }, 0, "job-a#1"))
        local viewer = startViewer(world, "unlocked")
        expect.equal(reasonOf(viewer.viewAsync(USER)), "OtherMode")
    end)

    spec.test("a slice another instance declares cannot be read from a view", function(expect)
        local world = createMemoryWorld()
        world.put(STORE, KEY, storedRecord({ balance = 2 }, 1, nil))
        local viewer = startViewer(world)
        local other =
            createPlayerData({ services = createMemoryWorld().server("job-other"), game = "spec", dataVersion = 1 })
        local gems = other.slice<<{ count: number }>>({ key = "gems", default = { count = 0 } })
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
