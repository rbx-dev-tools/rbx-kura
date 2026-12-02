-- Requirement S3, design 30.5: the two-step deployment on the memory world. An older build and a
-- newer build run on the same records; the newer one writes the pair the older one wrote until the
-- switch of its own newest pair is on, so the older one never refuses a record, a new player's
-- included. A rollback after the switch loses nothing written before it; a `down` that fails
-- writes the newest pair and is reported; a slice that holds a move writes its newest pair; a
-- renewal with nothing changed writes the same stored form, and a switch that turns on makes the
-- next save encode the slice again (E10).
local PlayerData = require("../..")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local SwitchFormat = require("../../modules/switches/SwitchFormat")
local Testing = require("../../testing")
local asTable = require("../../libraries/asTable")

local ALICE, BRUNO, CLARA = 1234567890, 1234567891, 1234567892
local NEWEST_SWITCH = "schema.inventory.codec2.v1"

type Fields = { [unknown]: unknown }

-- How many times each entry of the newer build's codec list encoded, by version.
type Encodes = { [number]: number }

-- One build of the game on one server of the world.
type Build = { playerData: PlayerData.PlayerData, inventory: PlayerData.Slice<Fields> }

local function fields(value: unknown): Fields
    return asTable(value) or {}
end

local function number(value: unknown): number
    return if type(value) == "number" then value else 0
end

-- The older build stores the inventory as `{ g = gold }` (codec 1, version 0). The newer build
-- renames `gold` to `coins` (step 1, with its way back) and stores it as `{ c = coins }` (codec 2).
-- `failingDown` gives the step a way back that raises.
local function startBuild(
    world: Testing.MemoryWorld,
    jobId: string,
    newer: boolean,
    encodes: Encodes?,
    failingDown: boolean?
): Build
    local services = world.server(jobId)
    local playerData = PlayerData.createPlayerData({
        services = services,
        game = "mygame",
        dataVersion = 1,
        environment = "test",
        rollout = "twoStep",
    })
    local name = PlayerData.buildName(
        { game = "mygame", environment = "test", dataVersion = 1 },
        SwitchFormat.STORE_KIND,
        nil,
        services.server.isStudio
    )
    PlayerData.createSwitches(playerData, {
        read = function(): unknown
            return (services.dataStores.getFresh(name.store, SwitchFormat.KEY))
        end,
        clock = services.clocks.clock,
        time = services.clocks.time,
        spawn = services.tasks.spawn,
        wait = services.tasks.wait,
        warn = services.report.warn,
        count = services.report.count,
    })
    local counted: Encodes = encodes or {}
    local function count(version: number)
        counted[version] = (counted[version] or 0) + 1
    end
    local v1: PlayerData.AnyCodec = {
        encode = function(value: Fields): unknown
            count(1)
            return { g = value.gold }
        end,
        decode = function(stored: unknown): Fields
            return { gold = fields(stored).g }
        end,
    }
    local v2: PlayerData.AnyCodec = {
        encode = function(value: Fields): unknown
            count(2)
            return { c = value.coins }
        end,
        decode = function(stored: unknown): Fields
            return { coins = fields(stored).c }
        end,
    }
    if not newer then
        local inventory = playerData.slice<<Fields>>({ key = "inventory", default = { gold = 0 }, codec = { v1 } })
        return { playerData = playerData, inventory = inventory }
    end
    local inventory = playerData.slice<<Fields>>({
        key = "inventory",
        default = { coins = 0 },
        codec = { v1, v2 },
        migrations = {
            {
                label = "coinsRenamed",
                up = function(old: unknown): unknown
                    return { coins = fields(old).gold }
                end,
                down = function(new: unknown): unknown
                    if failingDown then
                        error("the way back is broken")
                    end
                    return { gold = fields(new).coins }
                end,
            },
        },
    })
    return { playerData = playerData, inventory = inventory }
end

-- The stored inventory of a player, its codec version and its migration version.
type Written = { stored: Fields, codec: number, version: number }

local function storedOf(world: Testing.MemoryWorld, build: Build, id: number): Written
    local name = build.playerData.nameOf(id)
    local record = fields(world.stored(name.store, name.key))
    local meta = fields(record.meta)
    return {
        stored = fields(fields(record.data).inventory),
        codec = number(fields(meta.codecs).inventory),
        version = number(fields(meta.versions).inventory),
    }
end

local function switchOn(world: Testing.MemoryWorld, names: { string })
    local name = PlayerData.buildName(
        { game = "mygame", environment = "test", dataVersion = 1 },
        SwitchFormat.STORE_KIND,
        nil,
        false
    )
    local value: { [string]: boolean } = {}
    for _, switch in names do
        value[switch] = true
    end
    world.put(name.store, SwitchFormat.KEY, value)
    world.advance(SwitchFormat.SWITCH_POLL_SECONDS + 1)
end

-- Loads, changes and releases a player on a build. `amount` is added to the field of that build.
local function play(expect: SpecTypes.Expect, build: Build, id: number, field: string, amount: number)
    local loaded = build.playerData.loadAsync(id)
    expect.truthy(loaded.ok, `loaded {id}`)
    if not loaded.ok then
        return
    end
    local updated = build.inventory.update(id, function(data: Fields): Fields?
        return { [field] = number(data[field]) + amount }
    end)
    expect.truthy(updated.ok, `updated {id}`)
    expect.equal(build.playerData.releaseAsync(loaded.value), "Saved")
end

return function(spec: SpecTypes.Spec)
    spec.test(
        "a newer build writes the older pair until its switch is on, and the older build reads it all",
        function(expect)
            local world = Testing.createMemoryWorld()
            local older = startBuild(world, "older", false)
            local newer = startBuild(world, "newer", true)
            expect.equal(newer.playerData.schema(), { inventory = { codec = 2, version = 1, switch = NEWEST_SWITCH } })
            -- The older build is live: its pair is switched on, as the tool does before the next build.
            switchOn(world, { "schema.inventory.codec1.v0" })

            play(expect, older, ALICE, "gold", 2)
            play(expect, newer, ALICE, "coins", 3)
            local written = storedOf(world, newer, ALICE)
            expect.equal(
                written,
                { stored = { g = 5 }, codec = 1, version = 0 },
                "the older pair, through the way back"
            )
            -- A new player on the newer build is written in the older pair too.
            play(expect, newer, BRUNO, "coins", 4)
            written = storedOf(world, newer, BRUNO)
            expect.equal(written, { stored = { g = 4 }, codec = 1, version = 0 })
            -- The older build reads both, and never refuses.
            play(expect, older, ALICE, "gold", 1)
            play(expect, older, BRUNO, "gold", 1)
            local held = older.playerData.loadAsync(ALICE)
            expect.equal(older.playerData.read(ALICE, older.inventory), { gold = 6 })
            if held.ok then
                older.playerData.releaseAsync(held.value)
            end

            -- Every server runs the newer build: the tool switches its pair on.
            switchOn(world, { "schema.inventory.codec1.v0", NEWEST_SWITCH })
            play(expect, newer, ALICE, "coins", 1)
            written = storedOf(world, newer, ALICE)
            expect.equal(written, { stored = { c = 7 }, codec = 2, version = 1 }, "the newest pair")
            expect.equal(world.failures, {})
        end
    )

    spec.test("a rollback after the switch loses nothing written before it", function(expect)
        local world = Testing.createMemoryWorld()
        local newer = startBuild(world, "newer", true)
        switchOn(world, { "schema.inventory.codec1.v0" })
        play(expect, newer, ALICE, "coins", 5)
        switchOn(world, { "schema.inventory.codec1.v0", NEWEST_SWITCH })
        play(expect, newer, BRUNO, "coins", 3)

        -- The newer build is rolled back: the older build reads what was written before the switch.
        local older = startBuild(world, "older", false)
        local alice = older.playerData.loadAsync(ALICE)
        expect.equal(alice.ok, true)
        expect.equal(older.playerData.read(ALICE, older.inventory), { gold = 5 })
        -- What was written after it is refused before the lock, and left as it was.
        local name = older.playerData.nameOf(BRUNO)
        local before = world.stored(name.store, name.key)
        local bruno = older.playerData.loadAsync(BRUNO)
        expect.equal(if bruno.ok then "ok" else bruno.reason, "NewerData")
        expect.equal(world.stored(name.store, name.key), before, "nothing written")
        -- The newer build, back, reads it.
        local again = startBuild(world, "newer-again", true)
        expect.equal(again.playerData.loadAsync(BRUNO).ok, true)
        expect.equal(again.playerData.read(BRUNO, again.inventory), { coins = 3 })
    end)

    spec.test("a down that fails writes the newest pair and is reported, and the save is kept", function(expect)
        local world = Testing.createMemoryWorld()
        local newer = startBuild(world, "newer", true, nil, true)
        switchOn(world, { "schema.inventory.codec1.v0" })
        play(expect, newer, ALICE, "coins", 2)
        local written = storedOf(world, newer, ALICE)
        expect.equal(written, { stored = { c = 2 }, codec = 2, version = 1 })
        expect.equal(world.counts["slices.down.failed"], 1)
        local warned = false
        for _, warning in world.warnings do
            warned = warned or string.find(warning, "the way back is broken", 1, true) ~= nil
        end
        expect.truthy(warned, "the failure is reported")
    end)

    spec.test("a renewal writes the same form, and a switch that turns on encodes again", function(expect)
        local world = Testing.createMemoryWorld()
        local encodes: Encodes = {}
        local newer = startBuild(world, "newer", true, encodes)
        switchOn(world, { "schema.inventory.codec1.v0" })
        expect.equal(newer.playerData.loadAsync(ALICE).ok, true)
        newer.inventory.update(ALICE, function(): Fields?
            return { coins = 9 }
        end)
        expect.equal(newer.playerData.saveAsync(ALICE), "Saved")
        expect.equal(newer.playerData.saveAsync(ALICE), "Saved")
        expect.equal(encodes[1], 1, "one encode of the older entry for two saves")
        switchOn(world, { "schema.inventory.codec1.v0", NEWEST_SWITCH })
        expect.equal(newer.playerData.saveAsync(ALICE), "Saved")
        expect.equal(encodes[1], 1, "the older entry is not run again")
        local written = storedOf(world, newer, ALICE)
        expect.equal(written, { stored = { c = 9 }, codec = 2, version = 1 })
    end)

    spec.test("a slice that holds a move writes its newest pair", function(expect)
        local world = Testing.createMemoryWorld()
        -- An older build kept the pets in their own slice.
        local older = PlayerData.createPlayerData({
            services = world.server("older"),
            game = "mygame",
            dataVersion = 1,
            environment = "test",
        })
        local pets = older.slice<<Fields>>({ key = "pets", default = {} })
        local loaded = older.loadAsync(CLARA)
        pets.update(CLARA, function(): Fields?
            return { cat = true }
        end)
        if loaded.ok then
            expect.equal(older.releaseAsync(loaded.value), "Saved")
        end
        local services = world.server("newer")
        local playerData = PlayerData.createPlayerData({
            services = services,
            game = "mygame",
            dataVersion = 1,
            environment = "test",
            rollout = "twoStep",
        })
        local switched: { [string]: boolean } = { ["schema.companions.codec0.v0"] = true }
        playerData.host.register({
            name = "spec-switches",
            zones = {},
            switchOn = function(name: string): boolean?
                return switched[name] == true
            end,
        })
        playerData.retiredSlice({ key = "pets" })
        local companions = playerData.slice<<Fields>>({
            key = "companions",
            default = {},
            migrations = {
                {
                    reads = { pets = "retired" },
                    move = function(_: unknown, sources: { [string]: unknown }): unknown
                        return sources.pets or {}
                    end,
                },
            },
        })
        local name = playerData.nameOf(CLARA)
        expect.equal(playerData.loadAsync(CLARA).ok, true)
        expect.equal(playerData.read(CLARA, companions), { cat = true })
        expect.equal(playerData.saveAsync(CLARA), "Saved")
        local meta = fields(fields(world.stored(name.store, name.key)).meta)
        expect.equal(fields(meta.versions), { pets = 1, companions = 1 })
    end)

    spec.test("twoStep without the switches module is refused at the seal", function(expect)
        local world = Testing.createMemoryWorld()
        local playerData = PlayerData.createPlayerData({
            services = world.server("job"),
            game = "mygame",
            dataVersion = 1,
            environment = "test",
            rollout = "twoStep",
        })
        playerData.slice({ key = "coins", default = { balance = 0 } })
        local message = expect.fails(function()
            playerData.loadAsync(ALICE)
        end)
        expect.truthy(string.find(message, 'rollout "twoStep" needs the switches module', 1, true) ~= nil, message)
    end)
end
