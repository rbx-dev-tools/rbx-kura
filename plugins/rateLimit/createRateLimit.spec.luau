-- The rate limit plugin on the core over the memory world (requirements E6, A14).
local SpecTypes = require("../../bench/spec/SpecTypes")
local createCoinsGame = require("../../src/testing/createCoinsGame")
local createMemoryWorld = require("../../src/testing/createMemoryWorld")
local createRateLimit = require("./createRateLimit")

type Coins = createCoinsGame.Coins

local ALICE, BOB = 1234567890, 2345678901

return function(spec: SpecTypes.Spec)
    spec.test("past its burst a player is refused with Limited, and nothing changes", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        local limit = createRateLimit(game.playerData, { operations = { "Coins.earn" }, perMinute = 6, burst = 3 })
        game.playerData.loadAsync(ALICE)
        game.playerData.loadAsync(BOB)
        for _ = 1, 3 do
            expect.truthy(game.playerData.apply(ALICE, game.earn, 1).ok)
        end
        local refused = game.playerData.apply(ALICE, game.earn, 1)
        expect.equal(if refused.ok then "ok" else refused.reason, "Limited")
        expect.equal(game.balance(ALICE), 3, "the refused operation changed nothing")
        expect.equal(limit.remaining(ALICE), 0)

        expect.truthy(game.playerData.apply(BOB, game.earn, 1).ok, "each player has a bucket")
        local session = game.playerData.host.sessionOf("player/u1234567890")
        if session ~= nil then
            local credit = game.playerData.host.apply(session, "Coins.earn", 1, "player/u2345678901")
            expect.truthy(credit.ok, "a credit from another record spends no token")
        end
        expect.truthy(game.playerData.apply(ALICE, game.spend, 1).ok, "an operation not named passes")
        expect.truthy(
            game.playerData.update(ALICE, game.coins, function(data: Coins): Coins?
                return { balance = data.balance + 1 }
            end).ok,
            "a plain update passes"
        )
    end)

    spec.test("the bucket refills at its rate, up to its burst", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        local limit = createRateLimit(game.playerData, { operations = { "Coins.earn" }, perMinute = 6, burst = 3 })
        game.playerData.loadAsync(ALICE)
        for _ = 1, 3 do
            game.playerData.apply(ALICE, game.earn, 1)
        end
        world.advance(10)
        expect.equal(limit.remaining(ALICE), 1, "one token every ten seconds")
        expect.truthy(game.playerData.apply(ALICE, game.earn, 1).ok)
        expect.equal(if game.playerData.apply(ALICE, game.earn, 1).ok then "ok" else "refused", "refused")
        world.advance(600)
        expect.equal(limit.remaining(ALICE), 3, "never more than the burst")
    end)

    spec.test("a session that ends forgets its bucket, and stop removes the hook", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        local limit = createRateLimit(game.playerData, { operations = { "Coins.earn" }, burst = 1 })
        local session = game.playerData.loadAsync(ALICE)
        game.playerData.apply(ALICE, game.earn, 1)
        expect.equal(limit.remaining(ALICE), 0)
        if session.ok then
            game.playerData.releaseAsync(session.value)
        end
        game.playerData.loadAsync(ALICE)
        expect.equal(limit.remaining(ALICE), 1, "a new session starts with a full bucket")
        game.playerData.apply(ALICE, game.earn, 1)
        limit.stop()
        expect.truthy(game.playerData.apply(ALICE, game.earn, 1).ok, "no limit once stopped")
    end)
end
