-- An announced restart (requirement E8), through the public API on the memory world: every record
-- saved at the announcement and again shortly before the announced time, and nothing closed: the
-- sessions go on, however late the restart comes, and BindToClose handles the real shutdown.
local SessionFormat = require("./SessionFormat")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local asTable = require("../../libraries/asTable")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")

local STORE = "spec.player.test.v1"
local FIRST, SECOND, THIRD = 1234567890, 1234567891, 1234567892
local NOTICE = 1800
local LEAD = SessionFormat.RESTART_SAVE_LEAD_SECONDS

-- The session id that owns the key of a player, nil when it is free, and the balance it holds.
local function stored(world: TestingTypes.MemoryWorld, userId: number): (string?, number?)
    local record = asTable(world.stored(STORE, `u{userId}`))
    local meta = if record then asTable(record.meta) else nil
    local owner = if meta then asTable(meta.owner) else nil
    local data = if record then asTable(record.data) else nil
    local coins = if data then asTable(data.coins) else nil
    return if owner and type(owner.sessionId) == "string" then owner.sessionId else nil,
        if coins and type(coins.balance) == "number" then coins.balance else nil
end

return function(spec: SpecTypes.Spec)
    spec.test("the announcement saves every record at once, and the players keep playing", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        game.playerData.loadAsync(FIRST)
        game.playerData.loadAsync(SECOND)
        game.playerData.apply(FIRST, game.earn, 5)
        game.playerData.apply(SECOND, game.earn, 8)
        local _, before = stored(world, FIRST)
        expect.truthy(before ~= 5, "nothing of it is saved yet")

        world.announceRestart("job-a", NOTICE)
        local firstOwner, first = stored(world, FIRST)
        local secondOwner, second = stored(world, SECOND)
        expect.equal(first, 5, "saved at the announcement, with no wait")
        expect.equal(second, 8)
        expect.truthy(firstOwner ~= nil and secondOwner ~= nil, "and still held")
        expect.equal(world.counts["restart.announced"], 1)

        world.advance(NOTICE - LEAD - 1)
        expect.truthy(game.playerData.apply(FIRST, game.earn, 1).ok, "the session goes on")
        expect.equal(game.playerData.canMoveValue(FIRST), true)
        expect.equal(world.counts["restart.saved"], nil)
        expect.equal(#world.failures, 0)
    end)

    spec.test("as the announced time nears, every record is saved again and none is released", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local released: { string } = {}
        game.playerData.signals.released.connect(function(id, how: string)
            table.insert(released, `{tostring(id)} {how}`)
        end)
        game.playerData.loadAsync(FIRST)
        game.playerData.loadAsync(SECOND)
        world.announceRestart("job-a", NOTICE)
        world.advance(NOTICE - LEAD - 1)
        game.playerData.apply(FIRST, game.earn, 5)
        game.playerData.apply(SECOND, game.earn, 8)
        -- Saved since the changes by nothing else: the periodic saves are not what is measured.
        world.advance(0)
        local _, early = stored(world, FIRST)
        expect.truthy(early ~= 5, "not saved before the second save")

        world.advance(1)
        expect.equal(world.counts["restart.saved"], 1)
        local firstOwner, first = stored(world, FIRST)
        local secondOwner, second = stored(world, SECOND)
        expect.equal(first, 5, "saved before the announced time")
        expect.equal(second, 8)
        expect.truthy(firstOwner ~= nil and secondOwner ~= nil, "and still held: nothing is released early")
        expect.equal(released, {})
        expect.equal(world.counts["restart.closed"], nil)

        -- The server stays open: changes, loads and moves of value go on.
        expect.truthy(game.playerData.apply(FIRST, game.earn, 1).ok)
        expect.equal(game.playerData.canMoveValue(FIRST), true)
        expect.truthy(game.playerData.loadAsync(THIRD).ok, "a player who joins now is loaded")
        expect.equal(#world.failures, 0)
    end)

    spec.test("a restart that comes long after its announced time finds everything saved", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        game.playerData.loadAsync(FIRST)
        world.announceRestart("job-a", NOTICE)
        world.advance(NOTICE)

        -- Ten minutes past the announced time the player who stayed still plays, and still saves.
        world.advance(600)
        expect.truthy(game.playerData.apply(FIRST, game.earn, 4).ok, "the session is still open")
        world.advance(2 * SessionFormat.RENEW_PERIOD_SECONDS)
        local owner, late = stored(world, FIRST)
        expect.truthy(owner ~= nil, "held all along")
        expect.equal(late, 4, "the periodic save still writes what the player does")

        -- The real shutdown is BindToClose, as for any close.
        expect.truthy(game.playerData.apply(FIRST, game.earn, 3).ok)
        local closed = false
        game.playerData.host.services.tasks.spawn(function()
            world.close("job-a")
            closed = true
        end)
        world.advance(1)
        expect.equal(closed, true)
        local after, balance = stored(world, FIRST)
        expect.equal(after, nil, "released by the close")
        expect.equal(balance, 7, "with the last changes")
        local other = createCoinsGame(world, "job-b")
        expect.truthy(other.playerData.loadAsync(FIRST).ok, "the next server loads it inside the call")
        expect.equal(other.balance(FIRST), 7)
        expect.equal(#world.failures, 0)
    end)

    spec.test("a restart announced with less notice than the lead is saved once, and stays open", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        game.playerData.loadAsync(FIRST)
        game.playerData.apply(FIRST, game.earn, 3)
        world.announceRestart("job-a", LEAD / 2)
        local owner, balance = stored(world, FIRST)
        expect.truthy(owner ~= nil)
        expect.equal(balance, 3)
        world.advance(LEAD)
        expect.equal(world.counts["restart.saved"], nil, "no second save: the first one was it")
        expect.truthy(game.playerData.apply(FIRST, game.earn, 1).ok)
    end)

    spec.test("a later announcement replaces the earlier one", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        game.playerData.loadAsync(FIRST)
        world.announceRestart("job-a", 300)
        world.advance(100)
        world.announceRestart("job-a", NOTICE)
        expect.equal(world.counts["restart.announced"], 2)
        world.advance(300)
        expect.equal(world.counts["restart.saved"], nil, "nothing at the time first announced")
        world.advance(NOTICE - 300)
        expect.equal(world.counts["restart.saved"], 1, "one second save, for the time announced last")
        expect.truthy((stored(world, FIRST)) ~= nil, "still held")
    end)

    spec.test("the same announcement repeated saves nothing again", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        game.playerData.loadAsync(FIRST)
        game.playerData.loadAsync(SECOND)
        local saves = 0
        game.playerData.signals.saved.connect(function()
            saves += 1
        end)
        world.announceRestart("job-a", NOTICE)
        expect.equal(saves, 2, "one write per record at the announcement")
        world.announceRestart("job-a", NOTICE)
        world.announceRestart("job-a", NOTICE)
        expect.equal(saves, 2, "none for the same time announced again")
        expect.equal(world.counts["restart.repeated"], 2)
        world.advance(NOTICE)
        expect.equal(world.counts["restart.saved"], 1, "and one second save")
    end)

    spec.test("a store that fails at the second save leaves it to the retries, and nothing is lost", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        game.playerData.loadAsync(FIRST)
        world.announceRestart("job-a", NOTICE)
        world.advance(NOTICE - LEAD - 1)
        game.playerData.apply(FIRST, game.earn, 4)
        world.failNext("UpdateAsync", `u{FIRST}`, "before")
        world.advance(1)
        local _, failed = stored(world, FIRST)
        expect.truthy(failed ~= 4, "the second save failed")
        world.advance(2 * SessionFormat.RENEW_PERIOD_SECONDS)
        local owner, balance = stored(world, FIRST)
        expect.truthy(owner ~= nil, "still held")
        expect.equal(balance, 4, "saved by the retry")
    end)

    spec.test("a server already closing ignores an announcement", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        game.playerData.loadAsync(FIRST)
        game.playerData.host.services.tasks.spawn(function()
            world.close("job-a")
        end)
        world.advance(1)
        world.announceRestart("job-a", NOTICE)
        expect.equal(world.counts["restart.announced"], nil)
    end)
end
