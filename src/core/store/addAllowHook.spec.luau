-- The `allow` of a slice handle (requirement A14): `store.allow` filtered on its slice, in the
-- one list of allow hooks of the instance, so every hook is asked in the order it was added.
local KuraTypes = require("../../KuraTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local answerReason = require("../../../bench/libraries/answerReason")
local anyHasText = require("../../../bench/libraries/anyHasText")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local hostOf = require("./hostOf")

type Coins = createCoinsGame.Coins
type Notes = { text: string }

local USER = 1234567890

local function reasonOf(result: unknown): string
    return answerReason(result, "none")
end

return function(spec: SpecTypes.Spec)
    spec.test("a slice hook refuses its slice alone and is never asked about another", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        local notes = game.store.slice({ key = "notes", default = { text = "" } })
        game.store.loadAsync(USER)
        local asked: { KuraTypes.Request } = {}
        local stop = game.coins.allow(function(request)
            table.insert(asked, request)
            return "Closed"
        end)

        expect.equal(reasonOf(game.store.apply(USER, game.earn, 5)), "Closed")
        local edited = game.coins.update(USER, function(data: Coins): Coins?
            return { balance = data.balance + 1 }
        end)
        expect.equal(reasonOf(edited), "Closed")
        local written = notes.update(USER, function(_: Notes): Notes?
            return { text = "hello" }
        end)
        expect.equal(reasonOf(written), "ok", "another slice is not refused")
        expect.equal(game.balance(USER), 0)
        expect.equal(#asked, 2, "never asked about the notes")
        expect.equal(asked[1], {
            id = USER,
            record = "player/u1234567890",
            slice = "coins",
            operation = "Coins.earn",
            args = 5,
            origin = "game",
            mandatory = false,
        }, "the request of store.allow")

        stop()
        expect.equal(reasonOf(game.store.apply(USER, game.earn, 5)), "ok", "the cleanup removed it")
        expect.equal(#asked, 2)
        stop()
        expect.equal(game.balance(USER), 5, "a second cleanup does nothing")
    end)

    spec.test("several hooks on one slice: each has its own cleanup", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        game.store.loadAsync(USER)
        local stopFirst = game.coins.allow(function(_)
            return "Limited"
        end)
        local stopSecond = game.coins.allow(function(_)
            return "Closed"
        end)
        expect.equal(reasonOf(game.store.apply(USER, game.earn, 1)), "Limited")
        stopFirst()
        expect.equal(reasonOf(game.store.apply(USER, game.earn, 1)), "Closed")
        stopSecond()
        expect.equal(reasonOf(game.store.apply(USER, game.earn, 1)), "ok")
    end)

    spec.test("instance and slice hooks are asked in the order they were added", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        game.store.loadAsync(USER)
        local order: { string } = {}
        local sliceAnswer: KuraTypes.AllowReason? = "Closed"
        local instanceAnswer: KuraTypes.AllowReason? = "Limited"
        local stopSlice = game.coins.allow(function(_)
            table.insert(order, "slice")
            return sliceAnswer
        end)
        game.store.allow(function(_: KuraTypes.Request): KuraTypes.AllowReason?
            table.insert(order, "instance")
            return instanceAnswer
        end)

        expect.equal(reasonOf(game.store.apply(USER, game.earn, 1)), "Closed", "the first refusal wins")
        expect.equal(order, { "slice" }, "no hook after the first refusal is asked")
        sliceAnswer = nil
        expect.equal(reasonOf(game.store.apply(USER, game.earn, 1)), "Limited", "a refusal by either refuses")
        expect.equal(order, { "slice", "slice", "instance" })

        stopSlice()
        game.coins.allow(function(_)
            table.insert(order, "slice again")
            return "Closed"
        end)
        expect.equal(reasonOf(game.store.apply(USER, game.earn, 1)), "Limited", "added last, asked last")
        expect.equal(game.balance(USER), 0)
    end)

    spec.test("a plug-in's reservation is asked before the allow hooks of an update", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        hostOf(game.store).register({
            name = "spec-reservation",
            zones = {},
            changeBlocked = function(_: KuraTypes.Session, _slice: string): KuraTypes.BlockReason?
                return "Busy"
            end,
        })
        game.store.loadAsync(USER)
        local asked = 0
        game.coins.allow(function(_)
            asked += 1
            return "Closed"
        end)
        local edited = game.coins.update(USER, function(data: Coins): Coins?
            return { balance = data.balance + 1 }
        end)
        expect.equal(reasonOf(edited), "Busy", "the reservation's reason")
        expect.equal(asked, 0, "the hook is not asked")
        -- An operation asks the hooks before its run, and the reservation after it, on what changed.
        expect.equal(reasonOf(game.store.apply(USER, game.earn, 1)), "Closed")
        expect.equal(asked, 1)
    end)

    spec.test("a slice hook that raises or yields is reported and refuses nothing", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        game.store.loadAsync(USER)
        game.coins.allow(function(_)
            error("the anti-cheat is broken", 0)
        end)
        game.coins.allow(function(_)
            coroutine.yield()
            return "Limited"
        end)
        expect.equal(reasonOf(game.store.apply(USER, game.earn, 5)), "ok")
        expect.equal(game.balance(USER), 5)
        expect.truthy(anyHasText(world.failures, "the anti-cheat is broken"), "the raise")
        expect.truthy(anyHasText(world.failures, "an allow hook yielded"), "the yield")
    end)

    spec.test(
        "a slice hook is asked about a credit and a receipt grant as mandatory, its answer ignored",
        function(expect)
            local world = createMemoryWorld()
            local game = createCoinsGame(world, "a")
            local session = game.store.loadAsync(USER)
            assert(session.ok, "no session")
            local origins: { string } = {}
            game.coins.allow(function(request)
                table.insert(origins, `{request.origin}{if request.mandatory then "!" else ""}`)
                return "Closed"
            end)
            local host = hostOf(game.store)
            expect.truthy(host.apply(session.value, "Coins.earn", 2, "player/u2345678901", "credit").ok, "a credit")
            expect.truthy(host.apply(session.value, "Coins.earn", 3, nil, "receipt").ok, "a grant")
            expect.equal(reasonOf(game.store.apply(USER, game.earn, 1)), "Closed")
            expect.equal(origins, { "credit!", "receipt!", "game" })
            expect.equal(game.balance(USER), 5)
        end
    )
end
