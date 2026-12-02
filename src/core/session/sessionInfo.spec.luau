-- What a game knows of a record it holds (requirement A31, design 32.2): `isNew` and the count of
-- sessions on `loaded` and through `info`, and the stamps of the service's key info.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createPlayerData = require("../store/createPlayerData")
local writeRecord = require("../record/writeRecord")

local USER = 1234567890
local STORE, KEY = "spec.player.test.v1", "u1234567890"

type Loaded = { isNew: boolean, sessions: number }

-- What `loaded` said, in order.
local function listen(playerData: PlayerDataTypes.PlayerData): { Loaded }
    local heard: { Loaded } = {}
    playerData.signals.loaded.connect(function(_: PlayerDataTypes.Id, isNew: boolean, sessions: number)
        table.insert(heard, { isNew = isNew, sessions = sessions })
    end)
    return heard
end

local function infoOf(playerData: PlayerDataTypes.PlayerData): PlayerDataTypes.RecordInfo
    local info = playerData.info(USER)
    if info == nil then
        error("no session is held")
    end
    return info
end

return function(spec: SpecTypes.Spec)
    spec.test("the load that creates a record is new, and the next one on another server is not", function(expect)
        local world = createMemoryWorld()
        local a = createCoinsGame(world, "a")
        local heard = listen(a.playerData)
        expect.equal(a.playerData.info(USER), nil)
        expect.truthy(a.playerData.loadAsync(USER).ok)
        expect.equal(heard, { { isNew = true, sessions = 1 } })
        local first = infoOf(a.playerData)
        expect.equal(first.isNew, true)
        expect.equal(first.sessions, 1)
        expect.truthy(first.created ~= nil and first.created == first.updated, "created and updated by write 1")
        expect.truthy(table.isfrozen(first), "the info is frozen")

        world.advance(60)
        expect.equal(a.playerData.saveAsync(USER), "Saved")
        local saved = infoOf(a.playerData)
        expect.equal(saved.created, first.created)
        expect.equal(saved.updated, (first.updated or 0) + 60)

        local session = a.playerData.sessionOf(USER)
        if session == nil then
            error("no session is held")
        end
        expect.equal(a.playerData.releaseAsync(session), "Saved")
        expect.equal(a.playerData.info(USER), nil)
        world.advance(60)
        local b = createCoinsGame(world, "b")
        local heardB = listen(b.playerData)
        expect.truthy(b.playerData.loadAsync(USER).ok)
        expect.equal(heardB, { { isNew = false, sessions = 2 } })
        local second = infoOf(b.playerData)
        expect.equal(second.created, first.created)
        expect.equal(second.updated, (first.updated or 0) + 120)
    end)

    spec.test("a tool's quiet load does not count, and the next player load does", function(expect)
        local world = createMemoryWorld()
        local tool = createCoinsGame(world, "tool")
        local heard = listen(tool.playerData)
        expect.truthy(tool.playerData.loadAsync(USER, nil, "quiet").ok)
        expect.equal(heard, { { isNew = false, sessions = 0 } })
        local session = tool.playerData.sessionOf(USER)
        if session == nil then
            error("no session is held")
        end
        expect.equal(tool.playerData.releaseAsync(session), "Saved")
        local game = createCoinsGame(world, "game")
        local heardGame = listen(game.playerData)
        expect.truthy(game.playerData.loadAsync(USER).ok)
        expect.equal(heardGame, { { isNew = true, sessions = 1 } })
    end)

    spec.test("an acquisition that landed and was reported as an error counts once (E2)", function(expect)
        local world = createMemoryWorld()
        local a = createCoinsGame(world, "a")
        world.failNext("UpdateAsync", KEY, "after")
        local result = a.startLoad(USER)
        expect.equal(result(), nil, "the first attempt raised")
        world.advance(1)
        local loaded = result()
        expect.truthy(loaded ~= nil and loaded.ok, "the retry found itself owner")
        local info = infoOf(a.playerData)
        expect.equal(info.sessions, 1)
        expect.equal(info.isNew, true)
    end)

    spec.test("a record from before the count starts from its acquisitions, and is not new", function(expect)
        local world = createMemoryWorld()
        world.put(
            STORE,
            KEY,
            writeRecord({
                format = 2,
                data = { coins = { balance = 12 } },
                meta = { owner = { epoch = 3, renewCount = 40 } },
                zones = {},
            })
        )
        local a = createCoinsGame(world, "a")
        local heard = listen(a.playerData)
        expect.truthy(a.playerData.loadAsync(USER).ok)
        expect.equal(heard, { { isNew = false, sessions = 4 } })
    end)

    spec.test("the numbers of each slice and the key info are read, and cannot be written", function(expect)
        local world = createMemoryWorld()
        world.put(
            STORE,
            KEY,
            writeRecord({
                format = 2,
                data = { level = 3 },
                meta = { owner = { epoch = 1, renewCount = 4 }, versions = { level = 1 } },
                zones = {},
            })
        )
        local playerData =
            createPlayerData({ services = world.server("a"), game = "spec", dataVersion = 1, environment = "test" })
        playerData.slice({
            key = "level",
            default = { value = 0 },
            migrations = {
                {
                    up = function(old: unknown): unknown
                        return old
                    end,
                },
                {
                    up = function(old: unknown): unknown
                        return { value = old }
                    end,
                },
            },
        })
        expect.truthy(playerData.loadAsync(USER).ok)
        local info = infoOf(playerData)
        expect.equal(info.format, 2)
        expect.equal(info.versions, { level = 2 })
        expect.equal(info.codecs, { level = 0 })
        expect.equal(info.userIds, { USER })
        expect.equal(info.metadata, {})
        local refused = pcall(function()
            info.versions.level = 0
        end)
        expect.equal(refused, false, "the numbers are frozen")
    end)

    spec.test("a plug-in may not claim the zone of the clock", function(expect)
        local world = createMemoryWorld()
        local a = createCoinsGame(world, "a")
        local refused = expect.fails(function()
            a.playerData.host.register({
                name = "thief",
                zones = { "clock" },
                merge = function(_: string, stored: unknown, _: unknown, _: PlayerDataTypes.SaveContext): unknown
                    return stored
                end,
            })
        end)
        expect.truthy(string.find(refused, "clock of the core", 1, true) ~= nil, refused)
    end)
end
