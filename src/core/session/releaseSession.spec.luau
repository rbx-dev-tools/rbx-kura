-- The save that releases and the `beforeSave` collectors (requirement A5, design 7.2, 11.4): it is
-- their last call, so a slice a plug-in reserves is waited for, and collected by a later try when
-- the first one had to go without it.
local KuraTypes = require("../../KuraTypes")
local SessionFormat = require("./SessionFormat")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local hostOf = require("../store/hostOf")

type Session = KuraTypes.Session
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
    release: () -> () -> KuraTypes.SaveOutcome?,
}

-- A loaded record with 10 coins, a collector that holds 7 more coins for the save and one that
-- writes a note, and a plug-in that reserves what the spec says, and that takes `closeSeconds` to
-- close when given.
local function stage(renewSeconds: number?, closeSeconds: number?): Stage
    local world = createMemoryWorld()
    local game = createCoinsGame(world, "a", renewSeconds)
    local store = game.store
    local reserved: string? = nil
    hostOf(store).register({
        name = "spec-reservation",
        zones = {},
        changeBlocked = function(_: Session, slice: string): KuraTypes.BlockReason?
            return if slice == reserved then "Busy" else nil
        end,
        beforeClose = function()
            if closeSeconds ~= nil then
                hostOf(store).services.tasks.wait(closeSeconds)
            end
        end,
    })
    local empty: Notes = { text = "" }
    local notes = store.slice({ key = "notes", default = empty })
    -- A slice no collector feeds.
    store.slice({ key = "unfed", default = empty })
    local collected = { coins = 0, notes = 0 }
    local held = 7
    game.coins.beforeSave(function(_: KuraTypes.Id, data: Coins): Coins?
        collected.coins += 1
        local flushed = held
        held = 0
        return { balance = data.balance + flushed }
    end)
    notes.beforeSave(function(_: KuraTypes.Id, _: Notes): Notes?
        collected.notes += 1
        return { text = `collected {collected.notes}` }
    end)
    local loaded = store.loadAsync(USER)
    assert(loaded.ok, "the record did not load")
    store.apply(USER, game.earn, 10)
    return {
        world = world,
        game = game,
        session = loaded.value,
        reserve = function(slice: string?)
            reserved = slice
        end,
        collected = collected,
        release = function(): () -> KuraTypes.SaveOutcome?
            local answer: { outcome: KuraTypes.SaveOutcome? } = {}
            hostOf(store).services.tasks.spawn(function()
                answer.outcome = store.releaseAsync(loaded.value)
            end)
            return function(): KuraTypes.SaveOutcome?
                return answer.outcome
            end
        end,
    }
end

-- The balance a server that loads the record next finds.
local function reloaded(world: TestingTypes.MemoryWorld): number?
    local later = createCoinsGame(world, "b")
    later.store.loadAsync(USER)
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
        expect.equal(hostOf(made.game.store).isHeld(made.session), true)
        expect.equal(made.collected, { coins = 0, notes = 0 }, "nothing was collected yet")
        expect.equal(made.game.store.canMoveValue(USER), false, "and value cannot move meanwhile")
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
        made.world.advance(SessionFormat.RENEW_PERIOD_SECONDS - 0.2)
        expect.equal(answer(), nil, "a release waits up to one renewal period")
        made.world.advance(0.4)
        expect.equal(answer(), "Saved", "and no more")
        expect.equal(made.collected, { coins = 0, notes = 1 })
        expect.equal(made.world.counts["collect.reserved"], 1)
        expect.equal(reloaded(made.world), 10)
    end)

    spec.test("at a longer period, the wait stops while the release still has time for its write", function(expect)
        -- 20 s: the period would allow 20 s, the 25 s a release has allow 15.
        local made = stage(20)
        made.reserve("coins")
        local answer = made.release()
        local most = SessionFormat.RELEASE_GIVE_UP_SECONDS - SessionFormat.RELEASE_WRITE_SECONDS
        made.world.advance(most - 0.2)
        expect.equal(answer(), nil, "longer than at the default period")
        -- A decision that comes this late still reaches the write (bench, seed 5 of
        -- `restartAnnouncedSlowStore` at 20 s: 5.5 s after the release began).
        made.reserve(nil)
        made.world.advance(0.2)
        expect.equal(answer(), "Saved")
        expect.equal(made.world.counts["collect.reserved"], nil, "nothing was skipped")
        expect.equal(reloaded(made.world), 17)
    end)

    spec.test("in a shutdown, the wait keeps the release its write within the budget", function(expect)
        -- A plug-in that takes all the time a shutdown gives the plug-ins: the releases of the
        -- shutdown start after it.
        local made = stage(20, SessionFormat.PLUGIN_CLOSE_SECONDS + 1)
        made.reserve("coins")
        made.world.close("a")
        local budget = SessionFormat.CLOSE_BUDGET_SECONDS - SessionFormat.RELEASE_WRITE_SECONDS
        made.world.advance(budget - 0.2)
        expect.equal(hostOf(made.game.store).isHeld(made.session), true, "the release still waits")
        made.world.advance(0.4)
        expect.equal(hostOf(made.game.store).isHeld(made.session), false, "then goes, with its write time left")
        expect.equal(made.world.counts["collect.reserved"], 1)
        expect.equal(reloaded(made.world), 10)
    end)

    spec.test("a later try of the release collects what the first had to skip, and nothing twice", function(expect)
        local made = stage()
        made.reserve("coins")
        local answer = made.release()
        made.world.failNext("UpdateAsync", KEY, "before")
        made.world.advance(SessionFormat.RENEW_PERIOD_SECONDS + 0.2)
        expect.equal(answer(), nil, "the first try was sent after the wait, and failed")
        expect.equal(made.collected, { coins = 0, notes = 1 })
        made.reserve(nil)
        made.world.advance(3)
        expect.equal(answer(), "Saved")
        expect.equal(made.collected, { coins = 1, notes = 1 }, "the other collector is not called a second time")
        expect.equal(made.world.counts["release.heldForReserved"], 1, "only the first try waits")
        expect.equal(reloaded(made.world), 17)
    end)

    spec.test("a release whose tries keep failing still makes a last one before its time is up", function(expect)
        -- No jitter here: tries at 0, 1, 3, 7 and 15 s, then a pause of a period that ends past the
        -- 25 s. The service answers again from 20 s, as when a throttle ends (bench, seed 27 of
        -- `matchEnd`): the pause is cut so a last try goes 3 s before the end, and lands.
        local made = stage()
        for _ = 1, 5 do
            made.world.failNext("UpdateAsync", KEY, "before")
        end
        local answer = made.release()
        local lastTry = SessionFormat.RELEASE_GIVE_UP_SECONDS - SessionFormat.RELEASE_LAST_TRY_SECONDS
        made.world.advance(lastTry - 0.2)
        expect.equal(answer(), nil, "five tries failed, and the release still holds the record")
        made.world.advance(0.4)
        expect.equal(answer(), "Saved", "the last try was not left unsent")
        expect.equal(reloaded(made.world), 17, "what the player had is in the key")
    end)

    spec.test("a collector that throws is reported with its stack and stops nothing", function(expect)
        local made = stage()
        local function broken(): Coins?
            error("boom", 0)
        end
        made.game.coins.beforeSave(function(_: KuraTypes.Id, _: Coins): Coins?
            return broken()
        end)
        expect.equal(made.game.store.saveAsync(USER), "Saved")
        expect.equal(#made.world.failures, 1)
        local failure = made.world.failures[1]
        expect.equal(string.find(failure, 'beforeSave of slice "coins" raised: boom\n', 1, true), 1)
        expect.truthy(string.find(failure, "function broken", 1, true), "the function that raised is in the stack")
        expect.equal(made.collected, { coins = 1, notes = 1 }, "the other collectors ran")
    end)
end
