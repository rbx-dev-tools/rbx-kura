-- An announced restart (requirement E8), through the public API on the memory world: every record
-- saved at the announcement, then saved and released before the restart, so the next server finds
-- it free and BindToClose has nothing left to write.
local SessionFormat = require("./SessionFormat")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local asTable = require("../../libraries/asTable")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local interceptCalls = require("../../testing/interceptCalls")

local STORE = "spec.player.test.v1"
local FIRST, SECOND = 1234567890, 1234567891
local NOTICE = 1800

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

        world.advance(NOTICE - SessionFormat.RESTART_MARGIN_SECONDS - 1)
        expect.truthy(game.playerData.apply(FIRST, game.earn, 1).ok, "the session goes on until the margin")
        expect.equal(game.playerData.canMoveValue(FIRST), true)
        expect.equal(world.counts["restart.closed"], nil)
        expect.equal(#world.failures, 0)
    end)

    spec.test(
        "as the restart nears, every record is saved and released, and the next server finds it free",
        function(expect)
            local world = createMemoryWorld()
            local game = createCoinsGame(world, "job-a")
            local released: { string } = {}
            game.playerData.signals.released.connect(function(id, how: string)
                table.insert(released, `{tostring(id)} {how}`)
            end)
            game.playerData.loadAsync(FIRST)
            game.playerData.loadAsync(SECOND)
            world.announceRestart("job-a", NOTICE)
            world.advance(NOTICE - SessionFormat.RESTART_MARGIN_SECONDS - 1)
            game.playerData.apply(FIRST, game.earn, 5)
            game.playerData.apply(SECOND, game.earn, 8)

            world.advance(1)
            expect.equal(world.counts["restart.closed"], 1)
            expect.equal(released, { `{FIRST} Saved`, `{SECOND} Saved` })
            local firstOwner, first = stored(world, FIRST)
            local secondOwner, second = stored(world, SECOND)
            expect.equal(firstOwner, nil, "released before the restart")
            expect.equal(secondOwner, nil)
            expect.equal(first, 5, "with everything, in the same write")
            expect.equal(second, 8)

            -- What a player does after that is refused, and said so: nothing is silently unsaved.
            local late = game.playerData.apply(FIRST, game.earn, 1)
            expect.equal(if late.ok then "ok" else late.reason, "NotLoaded")
            local again = game.playerData.loadAsync(FIRST)
            expect.equal(if again.ok then "ok" else again.reason, "Closing", "and this server loads nothing more")

            -- The next server of the player does not wait for a takeover.
            local other = createCoinsGame(world, "job-b")
            expect.truthy(other.playerData.loadAsync(FIRST).ok, "loaded inside the call")
            expect.equal(other.balance(FIRST), 5)
            expect.equal(#world.failures, 0)
        end
    )

    spec.test("BindToClose after the early release sends nothing more", function(expect)
        local calls = 0
        local memory = createMemoryWorld()
        local world = interceptCalls(memory, function(when: TestingTypes.FailWhen)
            if when == "before" then
                calls += 1
            end
        end)
        local game = createCoinsGame(world, "job-a")
        game.playerData.loadAsync(FIRST)
        memory.announceRestart("job-a", NOTICE)
        memory.advance(NOTICE)
        expect.equal((stored(memory, FIRST)), nil)
        local before = calls
        local closed = false
        game.playerData.host.services.tasks.spawn(function()
            memory.close("job-a")
            closed = true
        end)
        expect.equal(closed, true, "the callback returns at once")
        expect.equal(calls, before, "with no request left to send")
    end)

    spec.test("a restart announced with less notice than the margin releases at once", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        game.playerData.loadAsync(FIRST)
        game.playerData.apply(FIRST, game.earn, 3)
        world.announceRestart("job-a", SessionFormat.RESTART_MARGIN_SECONDS / 2)
        world.advance(0)
        local owner, balance = stored(world, FIRST)
        expect.equal(owner, nil)
        expect.equal(balance, 3)
    end)

    spec.test("a later announcement replaces the earlier one", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        game.playerData.loadAsync(FIRST)
        world.announceRestart("job-a", 300)
        world.advance(100)
        world.announceRestart("job-a", NOTICE)
        world.advance(300)
        expect.truthy((stored(world, FIRST)) ~= nil, "still held past the time first announced")
        expect.truthy(game.playerData.apply(FIRST, game.earn, 1).ok)
        world.advance(NOTICE - 300)
        expect.equal((stored(world, FIRST)), nil, "released for the time announced last")
        expect.equal(world.counts["restart.closed"], 1)
    end)

    spec.test(
        "a store that fails at the early release leaves the rest to the retries, within the margin",
        function(expect)
            local world = createMemoryWorld()
            local game = createCoinsGame(world, "job-a")
            game.playerData.loadAsync(FIRST)
            game.playerData.apply(FIRST, game.earn, 4)
            world.announceRestart("job-a", NOTICE)
            world.advance(NOTICE - SessionFormat.RESTART_MARGIN_SECONDS - 1)
            world.failNext("UpdateAsync", `u{FIRST}`, "before")
            world.failNext("UpdateAsync", `u{FIRST}`, "before")
            world.advance(1)
            expect.truthy((stored(world, FIRST)) ~= nil, "the first tries failed")
            world.advance(SessionFormat.RESTART_MARGIN_SECONDS - 1)
            local owner, balance = stored(world, FIRST)
            expect.equal(owner, nil, "released before the announced time")
            expect.equal(balance, 4)
        end
    )
end
