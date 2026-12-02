-- What a view knows of a record (requirement A31, design 32.2): its holder when another server
-- holds it, the numbers of each slice as stored, its count of sessions and the key's times; and
-- that none of it can be written.
local PlayerDataTypes = require("../../PlayerDataTypes")
local RecordTypes = require("../record/RecordTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local storedInfo = require("./storedInfo")

local USER = 1234567890
local FACTS: RecordTypes.KeyFacts = { created = 1800000000, updated = 1800000090, userIds = { USER }, metadata = {} }

local function record(sessionId: string?, clock: unknown, versions: { [string]: number }?): RecordTypes.Record
    return {
        format = 2,
        data = {},
        meta = { owner = { sessionId = sessionId, epoch = 5, renewCount = 2 }, versions = versions },
        zones = if clock ~= nil then { clock = clock } else {},
    }
end

local function viewInfo(playerData: PlayerDataTypes.PlayerData): PlayerDataTypes.View
    local viewed = playerData.viewAsync(USER)
    if not viewed.ok then
        error(`the view was refused: {viewed.reason}`)
    end
    return viewed.value
end

return function(spec: SpecTypes.Spec)
    spec.test("a view of a record held elsewhere names its server, place and since when", function(expect)
        local world = createMemoryWorld()
        world.advance(30)
        local holder = createCoinsGame(world, "job-a")
        expect.truthy(holder.playerData.loadAsync(USER).ok)
        world.advance(60)
        local viewer = createCoinsGame(world, "job-b")
        local view = viewInfo(viewer.playerData)
        expect.equal(view.held, true)
        local info = view.info
        if info == nil then
            error("a view of a record that exists has its info")
        end
        expect.equal(info.holder, { server = "job-a", place = 1234567890, since = 1800000030 })
        expect.equal(info.sessions, 1)
        expect.equal(info.isNew, false)
        expect.equal(info.created, 1800000030)
        expect.equal(info.userIds, { USER })
        local named = info.holder
        expect.truthy(table.isfrozen(info) and named ~= nil and table.isfrozen(named), "the info is frozen")
        local changed = pcall(function()
            if named ~= nil then
                named.server = "job-b"
            end
        end)
        expect.equal(changed, false, "the holder cannot be written")
    end)

    spec.test("a view of a free record names no holder, and an absent key has no info", function(expect)
        local world = createMemoryWorld()
        local viewer = createCoinsGame(world, "job-b")
        local absent = viewInfo(viewer.playerData)
        expect.equal(absent.exists, false)
        expect.equal(absent.info, nil)
        local game = createCoinsGame(world, "job-a")
        expect.truthy(game.playerData.loadAsync(USER).ok)
        local session = game.playerData.sessionOf(USER)
        expect.truthy(session ~= nil and game.playerData.releaseAsync(session) == "Saved")
        world.advance(60)
        local free = viewInfo(createCoinsGame(world, "job-c").playerData).info
        expect.equal(if free then free.holder else "no info", nil)
        expect.equal(if free then free.sessions else nil, 1)
    end)

    spec.test("a view of a record held here answers the session's info, with no holder", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        expect.truthy(game.playerData.loadAsync(USER).ok)
        local info = viewInfo(game.playerData).info
        expect.equal(if info then info.isNew else nil, true)
        expect.equal(if info then info.holder else "no info", nil)
    end)

    spec.test("a stamp of another session, or none, gives the server alone", function(expect)
        local stale = { sessions = 4, holder = { session = "job-old#1", place = 1234567890, since = 1700000000 } }
        local fromStale = storedInfo(record("job-new#2", stale, nil), FACTS)
        expect.equal(fromStale.holder, { server = "job-new" })
        local older = storedInfo(record("job-new#2", nil, { coins = 3 }), nil)
        expect.equal(older.holder, { server = "job-new" })
        expect.equal(older.sessions, 5, "a record from before the zone counts its acquisitions")
        expect.equal(older.versions, { coins = 3 })
        expect.equal(older.created, nil)
        local foreign = storedInfo(record("not a session id", nil, nil), FACTS)
        expect.equal(foreign.holder, {})
    end)
end
