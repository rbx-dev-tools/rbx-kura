-- The size of the whole record (requirement E7), from the public API: an edit that would make the
-- declared slices too large together is refused with a reason, a save whose record would reach
-- the limit of a key is not sent, large records are reported, and the size costs one encoding of
-- what changed.
local PlayerDataTypes = require("../../PlayerDataTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SliceFormat = require("../slices/SliceFormat")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local asTable = require("../../libraries/asTable")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createPlayerData = require("../store/createPlayerData")
local encodeRobloxJson = require("../../../bench/fakes/encodeRobloxJson")

local USER_ID = 1234567890
local STORE, KEY = "spec.player.test.v1", "u1234567890"
local MIB = 1024 * 1024

type Text = { text: string }

local function createGame(
    world: TestingTypes.MemoryWorld,
    jobId: string,
    live: boolean?
): (PlayerDataTypes.PlayerData, PlayerDataTypes.Slice<Text>, PlayerDataTypes.Slice<Text>)
    local services = world.server(jobId)
    if live then
        -- A live server: the development checks, which measure the stored form at every edit, are off.
        services.server.testWorld = nil
    end
    local playerData = createPlayerData({
        services = services,
        game = "spec",
        dataVersion = 1,
        environment = "test",
        maxBytes = 3 * MIB,
    })
    local empty: Text = { text = "" }
    return playerData,
        playerData.slice({ key = "first", default = empty }),
        playerData.slice({ key = "second", default = empty })
end

local function write(slice: PlayerDataTypes.Slice<Text>, length: number)
    return slice.update(USER_ID, function(): Text
        return { text = string.rep("x", length) }
    end)
end

local function storedBytes(world: TestingTypes.MemoryWorld): number
    return #encodeRobloxJson(world.stored(STORE, KEY))
end

return function(spec: SpecTypes.Spec)
    spec.test(
        "an edit that makes the slices too large together is refused, and one that shrinks is not",
        function(expect)
            local world = createMemoryWorld(nil)
            local playerData, first, second = createGame(world, "job-a")
            expect.truthy(playerData.loadAsync(USER_ID).ok)
            expect.truthy(write(first, 2 * MIB).ok, "each slice is under its own limit")
            local over = write(second, 1.5 * MIB)
            expect.equal(over.ok, false)
            if not over.ok then
                expect.equal(over.reason, "TooLarge")
                expect.truthy(string.find(tostring(over.detail), "the record would take", 1, true) ~= nil)
            end
            local held = playerData.read(USER_ID, second)
            expect.equal(if held then #held.text else -1, 0, "the slice is unchanged")
            expect.truthy(write(second, 0.5 * MIB).ok, "under the limit of the record")
            expect.equal(write(second, 1.2 * MIB).ok, false)
            expect.truthy(write(first, 1 * MIB).ok, "a slice may always shrink")
            expect.truthy(write(second, 1.2 * MIB).ok, "and the room it left can be used")
            expect.equal(playerData.saveAsync(USER_ID), "Saved")
        end
    )

    spec.test("a record of 4,194,303 bytes is saved, and one byte more is not sent", function(expect)
        local world = createMemoryWorld({ encode = encodeRobloxJson })
        local playerData, first = createGame(world, "job-a")
        local loaded = playerData.loadAsync(USER_ID)
        expect.truthy(loaded.ok)
        expect.equal(playerData.saveAsync(USER_ID), "Saved")
        if loaded.ok then
            playerData.releaseAsync(loaded.value)
        end
        -- A slice of another build, which this one keeps as the key holds it: an edit cannot see it.
        local record = asTable(world.stored(STORE, KEY))
        local data = if record then asTable(record.data) else nil
        if record == nil or data == nil then
            expect.truthy(false, "a record was stored")
            return
        end
        data.legacy = string.rep("y", 1.3 * MIB)
        world.put(STORE, KEY, record)
        expect.truthy(playerData.loadAsync(USER_ID).ok)
        -- Renewals until the counters of the record have two digits, and keep them for a while.
        world.advance(150)
        expect.truthy(write(first, 2.5 * MIB).ok)
        world.advance(60)
        expect.equal(playerData.saveAsync(USER_ID), "Saved")
        local limit = SliceFormat.VALUE_LIMIT_BYTES
        local room = limit - 1 - storedBytes(world)
        expect.truthy(room > 0 and room < 0.5 * MIB, `{room} bytes left under the limit`)

        expect.truthy(write(first, 2.5 * MIB + room).ok)
        expect.equal(playerData.saveAsync(USER_ID), "Saved")
        expect.equal(storedBytes(world), limit - 1, "the largest value a key holds")

        expect.truthy(write(first, 2.5 * MIB + room + 1).ok, "the declared slices are under their limit")
        expect.equal(playerData.saveAsync(USER_ID), "Failed")
        expect.equal(storedBytes(world), limit - 1, "nothing was sent")
        expect.equal(world.counts["record.tooLarge"], 1)
        local said = false
        for _, warning in world.warnings do
            said = said or string.find(warning, `takes {limit} bytes`, 1, true) ~= nil
        end
        expect.truthy(said, "the warning gives the size")
        expect.equal(playerData.canMoveValue(USER_ID), false, "value stays in while the record cannot be saved")

        expect.truthy(write(first, 2 * MIB).ok)
        world.advance(60)
        expect.equal(playerData.saveAsync(USER_ID), "Saved", "a smaller record saves again")
    end)

    spec.test("a large record is reported once, and so is a large average", function(expect)
        local world = createMemoryWorld(nil)
        local playerData, first = createGame(world, "job-a")
        expect.truthy(playerData.loadAsync(USER_ID).ok)
        expect.equal(playerData.saveAsync(USER_ID), "Saved")
        expect.equal(world.counts["record.large"], nil)
        expect.truthy(write(first, 1.1 * MIB).ok)
        expect.equal(playerData.saveAsync(USER_ID), "Saved")
        expect.equal(world.counts["record.large"], 1)
        expect.equal(world.counts["record.averageLarge"], 1)
        world.advance(60)
        expect.equal(world.counts["record.large"], 1, "once per session")
        expect.equal(world.counts["record.averageLarge"], 1, "once per instance")
    end)

    spec.test("a save encodes a changed slice once for its size, and a renewal encodes none", function(expect)
        local slices = 0
        local json: ServiceTypes.Json = {
            encode = function(value: unknown): string
                local fields = asTable(value)
                if fields ~= nil and type(fields.text) == "string" then
                    slices += 1
                end
                return encodeRobloxJson(value)
            end,
        }
        local world = createMemoryWorld(json)
        local playerData, first = createGame(world, "job-a", true)
        expect.truthy(playerData.loadAsync(USER_ID).ok)
        -- The values the load read are measured once, at the first edit.
        expect.truthy(write(first, 10).ok)
        expect.equal(playerData.saveAsync(USER_ID), "Saved")
        slices = 0
        expect.truthy(write(first, 1000).ok)
        expect.equal(slices, 0, "the edit estimates the size, with no encoding")
        expect.equal(playerData.saveAsync(USER_ID), "Saved")
        expect.equal(slices, 1, "one encoding of the slice that changed, for the whole save")
        world.advance(35)
        expect.equal(slices, 1, "three renewals with nothing changed encoded no slice")
    end)

    spec.test("a string slice is measured once, not at every edit of another slice", function(expect)
        local world = createMemoryWorld(nil)
        local services = world.server("job-a")
        services.server.testWorld = nil
        local playerData =
            createPlayerData({ services = services, game = "spec", dataVersion = 1, environment = "test" })
        local encoded = 0
        playerData.slice({
            key = "build",
            default = string.rep("b", 1000),
            codec = {
                encode = function(value: string): unknown
                    encoded += 1
                    return value
                end,
                decode = function(stored: unknown): string
                    return if type(stored) == "string" then stored else ""
                end,
            },
        })
        local coins = playerData.slice({ key = "coins", default = 0 })
        expect.truthy(playerData.loadAsync(USER_ID).ok)
        encoded = 0
        for _ = 1, 10 do
            expect.truthy(coins.update(USER_ID, function(value: number): number
                return value + 1
            end).ok)
        end
        expect.equal(encoded, 1, "measured at the first edit, then known")
    end)
end
