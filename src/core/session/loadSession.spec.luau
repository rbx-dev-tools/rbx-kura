-- The load and the handover between servers (design 7.5, 7.6), on the simulated services. The
-- bench proves the protocol under faults and interleavings; these are its plain cases.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local asTable = require("../../libraries/asTable")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")

local USER_ID = 1234567890
local STORE, KEY = "spec.player.test.v1", "u1234567890"

-- A field of the stored record's `meta.owner`.
local function ownerField(world: TestingTypes.MemoryWorld, field: string): unknown
    local record = asTable(world.stored(STORE, KEY))
    local meta = if record then asTable(record.meta) else nil
    local owner = if meta then asTable(meta.owner) else nil
    return if owner then owner[field] else nil
end

-- The release request the stored record carries, if any.
local function releaseRequest(world: TestingTypes.MemoryWorld): unknown
    local record = asTable(world.stored(STORE, KEY))
    local meta = if record then asTable(record.meta) else nil
    return if meta then meta.release else nil
end

return function(spec: SpecTypes.Spec)
    spec.test("a load of a new player takes the record and writes no data", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local loaded = game.playerData.loadAsync(USER_ID)
        expect.truthy(loaded.ok)
        expect.equal(game.balance(USER_ID), 0, "the default")
        expect.equal(ownerField(world, "sessionId"), "job-a#1")
        expect.equal(ownerField(world, "epoch"), 1)
        local record = asTable(world.stored(STORE, KEY))
        expect.equal(if record then record.data else nil, {}, "write 1 never writes data (E5)")
    end)

    spec.test("a holder that is alive releases on request and the taker finds everything", function(expect)
        local world = createMemoryWorld()
        local first, second = createCoinsGame(world, "job-a"), createCoinsGame(world, "job-b")
        first.playerData.loadAsync(USER_ID)
        first.playerData.apply(USER_ID, first.earn, 40)
        local released: { string } = {}
        first.playerData.signals.released.connect(function(_, how: string)
            table.insert(released, how)
        end)

        local result = second.startLoad(USER_ID)
        expect.equal(result(), nil, "the taker waits")
        expect.equal(ownerField(world, "sessionId"), "job-a#1", "and takes nothing")
        -- The holder reads the request at its next renewal, stops value moving and releases.
        world.advance(15)
        expect.equal(released, { "Requested" })
        expect.equal(first.balance(USER_ID), nil, "the holder's session ended")
        local loaded = result()
        expect.truthy(loaded ~= nil and loaded.ok, "the taker loaded")
        expect.equal(second.balance(USER_ID), 40, "with what the holder had in memory")
        expect.equal(ownerField(world, "epoch"), 2, "the epoch went up")
    end)

    spec.test("a dead holder is taken over after the lease and its margin, not before", function(expect)
        local world = createMemoryWorld()
        local first, second = createCoinsGame(world, "job-a"), createCoinsGame(world, "job-b")
        first.playerData.loadAsync(USER_ID)
        first.playerData.apply(USER_ID, first.earn, 7)
        expect.equal(first.playerData.saveAsync(USER_ID), "Saved")
        world.stop("job-a")

        local result = second.startLoad(USER_ID)
        world.advance(34.9)
        expect.equal(result(), nil, "35 s have not passed on the taker's clock")
        expect.equal(ownerField(world, "sessionId"), "job-a#1")
        world.advance(5)
        local loaded = result()
        expect.truthy(loaded ~= nil and loaded.ok, "taken over")
        expect.equal(second.balance(USER_ID), 7, "with the last saved state")
        expect.equal(ownerField(world, "sessionId"), "job-b#1")
    end)

    spec.test("a frozen holder that resumes lets no value out and loses its session", function(expect)
        local world = createMemoryWorld()
        local first, second = createCoinsGame(world, "job-a"), createCoinsGame(world, "job-b")
        first.playerData.loadAsync(USER_ID)
        first.playerData.apply(USER_ID, first.earn, 50)
        first.playerData.saveAsync(USER_ID)
        local lost = 0
        first.playerData.signals.sessionLost.connect(function()
            lost += 1
        end)

        world.freeze("job-a")
        local result = second.startLoad(USER_ID)
        world.advance(60)
        local loaded = result()
        expect.truthy(loaded ~= nil and loaded.ok, "the record was taken while the holder was frozen")
        -- Before any thread of the resumed server has run: the clock alone stops value moving.
        expect.equal(first.playerData.canMoveValue(USER_ID), false)
        local spent = first.playerData.apply(USER_ID, first.spend, 10)
        expect.equal(if spent.ok then "ok" else spent.reason, "NotConfirmed")
        world.thaw("job-a")
        world.advance(1)
        expect.equal(lost, 1, "its first save said NotOwned")
        expect.equal(second.balance(USER_ID), 50, "and wrote nothing over the new owner")
    end)

    spec.test("an acquisition that landed and raised is adopted with no lease", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        world.failNext("UpdateAsync", KEY, "after")
        world.failNext("UpdateAsync", KEY, "before")
        local result = game.startLoad(USER_ID)
        expect.equal(result(), nil, "the first attempt raised")
        world.advance(1)
        local loaded = result()
        expect.truthy(loaded ~= nil and loaded.ok, "the retry found itself owner")
        expect.equal(ownerField(world, "epoch"), 1, "and did not take the record twice")
        expect.equal(game.playerData.canMoveValue(USER_ID), false, "no lease until a save lands")
        world.advance(2)
        expect.equal(game.playerData.canMoveValue(USER_ID), true, "the first Saved starts it")
    end)

    spec.test("a quiet load leaves a live holder alone: no request, nothing written, and it says Held", function(expect)
        local world = createMemoryWorld()
        local first, tool = createCoinsGame(world, "job-a"), createCoinsGame(world, "job-tool")
        first.playerData.loadAsync(USER_ID)
        first.playerData.apply(USER_ID, first.earn, 40)
        local released: { string } = {}
        first.playerData.signals.released.connect(function(_, how: string)
            table.insert(released, how)
        end)
        local answer: { result: PlayerDataTypes.Result<PlayerDataTypes.Session>? } = {}
        tool.playerData.host.services.tasks.spawn(function()
            answer.result = tool.playerData.loadAsync(USER_ID, nil, "quiet")
        end)
        expect.equal(answer.result, nil, "it watches the holder")
        expect.equal(releaseRequest(world), nil, "and asks it nothing")
        -- The holder renews within its period: somebody lives there.
        world.advance(15)
        local result = answer.result
        expect.equal(if result ~= nil and not result.ok then result.reason else "none", "Held")
        expect.equal(releaseRequest(world), nil)
        expect.equal(ownerField(world, "sessionId"), "job-a#1")
        world.advance(30)
        expect.equal(released, {}, "the holder was never asked for its record")
        expect.equal(first.balance(USER_ID), 40)
        expect.equal(first.playerData.canMoveValue(USER_ID), true)
    end)

    spec.test("a quiet load takes over a holder that stayed still for the lease and its margin", function(expect)
        local world = createMemoryWorld()
        local first, tool = createCoinsGame(world, "job-a"), createCoinsGame(world, "job-tool")
        first.playerData.loadAsync(USER_ID)
        first.playerData.apply(USER_ID, first.earn, 7)
        first.playerData.saveAsync(USER_ID)
        world.stop("job-a")
        local answer: { result: PlayerDataTypes.Result<PlayerDataTypes.Session>? } = {}
        tool.playerData.host.services.tasks.spawn(function()
            answer.result = tool.playerData.loadAsync(USER_ID, nil, "quiet")
        end)
        world.advance(34.9)
        expect.equal(answer.result, nil, "35 s have not passed on its clock")
        expect.equal(releaseRequest(world), nil)
        world.advance(5)
        local result = answer.result
        expect.truthy(result ~= nil and result.ok, "taken over")
        expect.equal(tool.balance(USER_ID), 7)
        expect.equal(ownerField(world, "sessionId"), "job-tool#1")
    end)

    spec.test("a quiet load does not end a session of its own server", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        game.playerData.loadAsync(USER_ID)
        game.playerData.apply(USER_ID, game.earn, 3)
        local quiet = game.playerData.loadAsync(USER_ID, nil, "quiet")
        expect.equal(if quiet.ok then "ok" else quiet.reason, "Held")
        expect.equal(game.balance(USER_ID), 3, "the session is still there")
        expect.equal(ownerField(world, "sessionId"), "job-a#1")
    end)

    spec.test("a second load on the same server waits for the release of the first", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local old = game.playerData.loadAsync(USER_ID)
        game.playerData.apply(USER_ID, game.earn, 3)
        local new = game.playerData.loadAsync(USER_ID)
        expect.truthy(new.ok, "the old session was released first")
        expect.equal(game.balance(USER_ID), 3)
        expect.equal(ownerField(world, "sessionId"), "job-a#2")
        if old.ok then
            expect.equal(game.playerData.releaseAsync(old.value), "NotOwned", "the old handle ends nothing")
        end
        expect.equal(ownerField(world, "sessionId"), "job-a#2", "the new session is still held")
    end)

    spec.test("a record that is not one is refused, and nothing is written", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        world.put(STORE, KEY, { coins = 12 })
        local loaded = game.playerData.loadAsync(USER_ID)
        expect.equal(if loaded.ok then "ok" else loaded.reason, "Corrupt")
        expect.equal(world.stored(STORE, KEY), { coins = 12 }, "the value is as it was")
        expect.equal(game.balance(USER_ID), nil)
    end)

    spec.test("a load during an outage gives up and writes nothing", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        world.setOutage(true)
        local result = game.startLoad(USER_ID)
        world.advance(89)
        expect.equal(result(), nil)
        world.advance(10)
        local loaded = result()
        expect.equal(if loaded == nil or loaded.ok then "ok" else loaded.reason, "Timeout")
        expect.equal(world.stored(STORE, KEY), nil)
    end)
end
