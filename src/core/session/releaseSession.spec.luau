-- The save that releases and the `beforeSave` collectors (requirement A5, design 7.2, 11.4): it is
-- their last call, so a slice a plug-in reserves is waited for, and collected by a later try when
-- the first one had to go without it.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")

type Session = PlayerDataTypes.Session
type Coins = createCoinsGame.Coins
type Notes = { text: string }

local USER = 1234567890
local KEY = "u1234567890"

type Stage = {
    world: TestingTypes.MemoryWorld,
    game: createCoinsGame.CoinsGame,
    session: Session,
    -- The slice a plug-in reserves now, if any.
    reserve: (slice: string?) -> (),
    -- How many times the collector of each slice was called.
    collected: { coins: number, notes: number },
    -- Starts the release in its own thread; the answer is nil while it is under way.
    release: () -> () -> PlayerDataTypes.SaveOutcome?,
}

-- A loaded record with 10 coins, a collector that holds 7 more coins for the save and one that
-- writes a note, and a plug-in that reserves what the spec says.
local function stage(): Stage
    local world = createMemoryWorld()
    local game = createCoinsGame(world, "a")
    local playerData = game.playerData
    local reserved: string? = nil
    playerData.host.register({
        name = "spec-reservation",
        zones = {},
        changeBlocked = function(_: Session, slice: string): PlayerDataTypes.Reason?
            return if slice == reserved then "Busy" else nil
        end,
    })
    local empty: Notes = { text = "" }
    local notes = playerData.slice({ key = "notes", default = empty })
    -- A slice no collector feeds.
    playerData.slice({ key = "unfed", default = empty })
    local collected = { coins = 0, notes = 0 }
    local held = 7
    playerData.beforeSave(game.coins, function(_: PlayerDataTypes.Id, data: Coins): Coins?
        collected.coins += 1
        local flushed = held
        held = 0
        return { balance = data.balance + flushed }
    end)
    playerData.beforeSave(notes, function(_: PlayerDataTypes.Id, _: Notes): Notes?
        collected.notes += 1
        return { text = `collected {collected.notes}` }
    end)
    local loaded = playerData.loadAsync(USER)
    assert(loaded.ok, "the record did not load")
    playerData.apply(USER, game.earn, 10)
    return {
        world = world,
        game = game,
        session = loaded.value,
        reserve = function(slice: string?)
            reserved = slice
        end,
        collected = collected,
        release = function(): () -> PlayerDataTypes.SaveOutcome?
            local answer: { outcome: PlayerDataTypes.SaveOutcome? } = {}
            playerData.host.services.tasks.spawn(function()
                answer.outcome = playerData.releaseAsync(loaded.value)
            end)
            return function(): PlayerDataTypes.SaveOutcome?
                return answer.outcome
            end
        end,
    }
end

-- The balance a server that loads the record next finds.
local function reloaded(world: TestingTypes.MemoryWorld): number?
    local later = createCoinsGame(world, "b")
    later.playerData.loadAsync(USER)
    return later.balance(USER)
end

return function(spec: SpecTypes.Spec)
    spec.test("a release with nothing reserved collects and goes at once", function(expect)
        local made = stage()
        local answer = made.release()
        expect.equal(answer(), "Saved")
        expect.equal(made.world.counts["release.heldForReserved"], nil)
        expect.equal(reloaded(made.world), 17)
    end)

    spec.test("a release waits for a reserved slice its collectors feed, then collects it", function(expect)
        local made = stage()
        made.reserve("coins")
        local answer = made.release()
        made.world.advance(2)
        expect.equal(answer(), nil, "the release waits")
        expect.equal(made.game.playerData.host.isHeld(made.session), true)
        expect.equal(made.collected, { coins = 0, notes = 0 }, "nothing was collected yet")
        expect.equal(made.game.playerData.exitsOpen(USER), false, "and the exits are closed meanwhile")
        -- What a transaction does once it is decided.
        made.reserve(nil)
        made.world.advance(0.2)
        expect.equal(answer(), "Saved")
        expect.equal(made.collected, { coins = 1, notes = 1 })
        expect.equal(made.world.counts["release.heldForReserved"], 1)
        expect.equal(made.world.counts["collect.reserved"], nil, "no slice was skipped")
        expect.equal(reloaded(made.world), 17, "what the collector held is in the key")
    end)

    spec.test("a reserved slice no collector feeds does not hold a release back", function(expect)
        local made = stage()
        made.reserve("unfed")
        local answer = made.release()
        expect.equal(answer(), "Saved")
        expect.equal(made.world.counts["release.heldForReserved"], nil)
    end)

    spec.test("the wait is bounded: the release then goes without the slice, and says so", function(expect)
        local made = stage()
        made.reserve("coins")
        local answer = made.release()
        made.world.advance(4.8)
        expect.equal(answer(), nil)
        made.world.advance(0.4)
        expect.equal(answer(), "Saved", "after five seconds")
        expect.equal(made.collected, { coins = 0, notes = 1 })
        expect.equal(made.world.counts["collect.reserved"], 1)
        expect.equal(reloaded(made.world), 10)
    end)

    spec.test("a later try of the release collects what the first had to skip, and nothing twice", function(expect)
        local made = stage()
        made.reserve("coins")
        local answer = made.release()
        made.world.failNext("UpdateAsync", KEY, "before")
        made.world.advance(5.2)
        expect.equal(answer(), nil, "the first try was sent after the wait, and failed")
        expect.equal(made.collected, { coins = 0, notes = 1 })
        made.reserve(nil)
        made.world.advance(3)
        expect.equal(answer(), "Saved")
        expect.equal(made.collected, { coins = 1, notes = 1 }, "the other collector is not called a second time")
        expect.equal(made.world.counts["release.heldForReserved"], 1, "only the first try waits")
        expect.equal(reloaded(made.world), 17)
    end)

    spec.test("a collector that throws is reported with its stack and stops nothing", function(expect)
        local made = stage()
        local function broken(): Coins?
            error("boom", 0)
        end
        made.game.playerData.beforeSave(made.game.coins, function(_: PlayerDataTypes.Id, _: Coins): Coins?
            return broken()
        end)
        expect.equal(made.game.playerData.saveAsync(USER), "Saved")
        expect.equal(#made.world.failures, 1)
        local failure = made.world.failures[1]
        expect.equal(string.find(failure, 'beforeSave of slice "coins" raised: boom\n', 1, true), 1)
        expect.truthy(string.find(failure, "function broken", 1, true), "the function that raised is in the stack")
        expect.equal(made.collected, { coins = 1, notes = 1 }, "the other collectors ran")
    end)
end
