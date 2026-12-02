-- The export of a player's data (requirement X5, design 32.8): every record of the player, the
-- profile and what its index lists, each in the stored form of its slices; read only, from memory
-- when held here, from the key otherwise.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createPlayerData = require("../store/createPlayerData")

local USER_ID = 1234567890

type Point = { x: number, y: number }
type Game = {
    playerData: PlayerDataTypes.PlayerData,
    earn: PlayerDataTypes.Operation<number, number>,
    build: PlayerDataTypes.Operation<number, nil>,
}

local function createGame(world: TestingTypes.MemoryWorld, jobId: string): Game
    local playerData = createPlayerData({
        services = world.server(jobId),
        game = "spec",
        dataVersion = 1,
        environment = "test",
        kinds = { slot = { maxSlots = 2 } },
    })
    local coins = playerData.slice({ key = "coins", default = { balance = 0 } })
    local origin: Point = { x = 0, y = 0 }
    local spawnAt = playerData.slice({
        key = "spawn",
        default = origin,
        codec = {
            encode = function(point: Point): unknown
                return `{point.x};{point.y}`
            end,
            decode = function(stored: unknown): Point
                local x, y = string.match(tostring(stored), "^(-?%d+);(-?%d+)$")
                return { x = tonumber(x) or 0, y = tonumber(y) or 0 }
            end,
        },
    })
    local plot = playerData.slice({ key = "plot", default = { blocks = 0 }, kind = "slot" })
    local earn = coins.operation({
        name = "Coins.earn",
        run = function(data, amount: number)
            return { balance = data.balance + amount }, data.balance + amount
        end,
    })
    spawnAt.operation({
        name = "Spawn.move",
        run = function(_data, to: Point)
            return to, nil
        end,
    })
    local build = plot.operation({
        name = "Plot.build",
        run = function(data, blocks: number)
            return { blocks = data.blocks + blocks }, nil
        end,
    })
    return { playerData = playerData, earn = earn, build = build }
end

return function(spec: SpecTypes.Spec)
    spec.test("every record of a player, from the key on another server and from memory here", function(expect)
        local world = createMemoryWorld()
        local game = createGame(world, "job-a")
        local playerData = game.playerData
        expect.truthy(playerData.loadAsync(USER_ID).ok, "loaded")
        playerData.apply(USER_ID, game.earn, 30)
        local slot = playerData.idOf({ kind = "slot", userId = USER_ID, slot = "main" })
        expect.truthy(playerData.createRecordAsync(slot).ok, "a slot")
        playerData.apply(slot, game.build, 5)
        expect.equal(playerData.saveAsync(slot), "Saved")
        expect.equal(playerData.saveAsync(USER_ID), "Saved")
        playerData.apply(USER_ID, game.earn, 10)

        local admin = createGame(world, "job-b")
        local stored = admin.playerData.exportAsync(USER_ID)
        local profile: unknown = {
            id = USER_ID,
            kind = "player",
            status = "found",
            data = { coins = { balance = 30 }, spawn = "0;0" },
        }
        local slotRecord: unknown = { id = slot, kind = "slot", status = "found", data = { plot = { blocks = 5 } } }
        local expected: unknown = { ok = true, value = { userId = USER_ID, records = { profile, slotRecord } } }
        expect.equal(stored, expected, "what was saved, the codec's stored form included")
        expect.equal(admin.playerData.sessionOf(USER_ID), nil, "nothing taken")

        local here = playerData.exportAsync(USER_ID)
        assert(here.ok, "exported here")
        expect.equal(here.value.records[1].data, { coins = { balance = 40 }, spawn = "0;0" }, "from memory")
        expect.equal(world.counts["records.exported"], 2)
        expect.equal(world.failures, {})
    end)

    spec.test("a player with no record, and a record that cannot be decoded", function(expect)
        local world = createMemoryWorld()
        local game = createGame(world, "job-a")
        local absent = game.playerData.exportAsync(USER_ID)
        expect.equal(absent, {
            ok = true,
            value = { userId = USER_ID, records = { { id = USER_ID, kind = "player", status = "absent", data = {} } } },
        })
        local name = game.playerData.nameOf(USER_ID)
        world.put(name.store, name.key, "not a record")
        local corrupt = game.playerData.exportAsync(USER_ID)
        assert(corrupt.ok, "exported")
        local record = corrupt.value.records[1]
        expect.equal(record.status, "refused")
        expect.equal(record.reason, "Corrupt")
    end)

    spec.test("a read that fails is that record's reason, and an id that names no player raises", function(expect)
        local world = createMemoryWorld()
        local game = createGame(world, "job-a")
        local name = game.playerData.nameOf(USER_ID)
        world.failNext("GetAsync", name.key, "before")
        local failed = game.playerData.exportAsync(USER_ID)
        assert(failed.ok, "exported")
        expect.equal(failed.value.records[1].reason, "ReadFailed")
        expect.fails(function()
            game.playerData.exportAsync(1.5)
        end)
    end)
end
