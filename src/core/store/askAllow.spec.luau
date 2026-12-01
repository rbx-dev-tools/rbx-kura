-- The public hooks around operations (requirement A14): `allow` before, `signals.applied` after.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")

type Coins = { balance: number }

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a refusing hook leaves the slice unchanged and returns its reason", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        game.playerData.loadAsync(USER)
        game.playerData.apply(USER, game.earn, 10)
        local asked: { PlayerDataTypes.Request } = {}
        local stop = game.playerData.allow(function(request: PlayerDataTypes.Request): PlayerDataTypes.Reason?
            table.insert(asked, request)
            return "Limited"
        end)

        local earned = game.playerData.apply(USER, game.earn, 5)
        expect.equal(if earned.ok then "ok" else earned.reason, "Limited")
        local updated = game.playerData.update(USER, game.coins, function(data: Coins): Coins?
            return { balance = data.balance + 1 }
        end)
        expect.equal(if updated.ok then "ok" else updated.reason, "Limited")
        local both = game.playerData.applyAll({
            game.playerData.step(USER, game.earn, 1),
            game.playerData.step(USER, game.spend, 1),
        })
        expect.equal(if both.ok then "ok" else both.reason, "Limited")
        expect.equal(game.balance(USER), 10, "nothing changed")
        expect.equal(asked[1], {
            id = USER,
            record = "player/u1234567890",
            slice = "coins",
            operation = "Coins.earn",
            args = 5,
            origin = "game",
        })
        expect.equal(
            asked[2],
            { id = USER, record = "player/u1234567890", slice = "coins", origin = "game" },
            "an update"
        )

        stop()
        expect.truthy(game.playerData.apply(USER, game.earn, 5).ok, "the hook was removed")
        expect.equal(game.balance(USER), 15)
    end)

    spec.test("a hook that raises is reported and refuses nothing", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        game.playerData.loadAsync(USER)
        game.playerData.allow(function(_: PlayerDataTypes.Request): PlayerDataTypes.Reason?
            error("the anti-cheat is broken", 0)
        end)
        local heard = 0
        game.playerData.allow(function(_: PlayerDataTypes.Request): PlayerDataTypes.Reason?
            heard += 1
            return nil
        end)
        expect.truthy(game.playerData.apply(USER, game.earn, 5).ok)
        expect.equal(game.balance(USER), 5)
        expect.equal(heard, 1, "the next hook is still asked")
        expect.equal(#world.failures, 1)
        expect.truthy(string.find(world.failures[1], "the anti-cheat is broken", 1, true) ~= nil, world.failures[1])
    end)

    spec.test("applied carries what moved, and a module's operation is asked with its counterpart", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        local events: { PlayerDataTypes.Applied } = {}
        game.playerData.signals.applied.connect(function(event: PlayerDataTypes.Applied)
            table.insert(events, event)
        end)
        local counterparts: { string } = {}
        game.playerData.allow(function(request: PlayerDataTypes.Request): PlayerDataTypes.Reason?
            if request.counterpart ~= nil then
                table.insert(counterparts, request.counterpart)
            end
            return nil
        end)
        local session = game.playerData.loadAsync(USER)
        game.playerData.apply(USER, game.earn, 30)
        if not session.ok then
            error("no session")
        end
        game.playerData.host.apply(session.value, "Coins.earn", 2, "player/u2345678901", "restore")
        expect.equal(counterparts, { "player/u2345678901" })
        expect.equal(#events, 2)
        local first = events[1]
        expect.equal(first.operation, "Coins.earn")
        expect.equal(first.id, USER)
        expect.equal(first.record, "player/u1234567890")
        expect.equal(first.deltas, { coins = 30 })
        expect.equal(first.balances, { coins = 30 })
        expect.equal(events[2].counterpart, "player/u2345678901")
        expect.equal(events[2].balances, { coins = 32 })
    end)

    spec.test("a hook that answers something other than a reason refuses nothing", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        game.playerData.loadAsync(USER)
        local answers: { unknown } = { false, true }
        for _, answer in answers do
            local hook = function(_: PlayerDataTypes.Request): unknown
                return answer
            end
            -- The defect under test: an answer outside `Reason?`, which a typed hook cannot give.
            local stop = game.playerData.allow((hook :: unknown) :: PlayerDataTypes.AllowHook)
            expect.truthy(game.playerData.apply(USER, game.earn, 1).ok, tostring(answer))
            stop()
        end
        expect.equal(game.balance(USER), 2)
        expect.equal(#world.failures, 1, "true is reported, false is a plain yes")
    end)
    spec.test("a credit and a receipt grant are never asked about; the rest is, with its origin", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        local session = game.playerData.loadAsync(USER)
        if not session.ok then
            error("no session")
        end
        local host = game.playerData.host
        local origins: { PlayerDataTypes.Origin } = {}
        game.playerData.allow(function(request: PlayerDataTypes.Request): PlayerDataTypes.Reason?
            table.insert(origins, request.origin)
            return "Closed"
        end)
        local credit = host.apply(session.value, "Coins.earn", 7, "player/u2345678901", "credit")
        expect.truthy(credit.ok, "a credit lands: refusing it could only block or park the entry")
        local granted = false
        host.within("receipt", function()
            granted = game.playerData.apply(USER, game.earn, 3).ok
        end)
        expect.truthy(granted, "a grant lands: refusing a paid purchase answers NotProcessedYet for ever")
        expect.equal(game.balance(USER), 10)
        expect.equal(host.apply(session.value, "Coins.earn", 1, nil, "restore").reason, "Closed")
        expect.equal(host.apply(session.value, "Coins.earn", 1, "player/u2345678901", "debit").reason, "Closed")
        local played = game.playerData.apply(USER, game.earn, 1)
        expect.equal(if played.ok then "ok" else played.reason, "Closed", "the thread is the game's again")
        expect.equal(origins, { "restore", "debit", "game" })
    end)
end
