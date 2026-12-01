-- The handle of a slice (requirements A2, A3, I1, A16): its totals and uniques are declared on it,
-- once and before the first load, and a definition that still holds them is refused, since Luau
-- would let the extra field through and the game would lose its moves of value.
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")

type Bag = { items: { [string]: boolean } }

local USER_ID = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a total is named once, measures a number, and is declared before the first load", function(expect)
        local game = createCoinsGame(createMemoryWorld(), "job-a")
        expect.fails(function()
            game.coins.total("coins", function(data)
                return data.balance
            end)
        end, "a total declared twice")
        expect.fails(function()
            game.coins.total("", function(data)
                return data.balance
            end)
        end, "a total with no name")
        expect.fails(function()
            game.coins.total("nan", function()
                return 0 / 0
            end)
        end, "a measure that gives no number")
        game.coins.total("doubled", function(data)
            return data.balance * 2
        end)
        game.playerData.loadAsync(USER_ID)
        local message = expect.fails(function()
            game.coins.total("late", function(data)
                return data.balance
            end)
        end, "a total declared after the first load")
        expect.truthy(string.find(message, "after the first load", 1, true), message)
    end)

    spec.test("a slice declared after the first load raises as late, naming the slice and the load", function(expect)
        local game = createCoinsGame(createMemoryWorld(), "job-a")
        game.playerData.loadAsync(USER_ID)
        local message = expect.fails(function()
            game.playerData.slice({ key = "pets", default = { count = 0 } })
        end, "a slice after the first load")
        local found =
            string.find(message, `^late slice: "pets" at .+ is declared after the first load, of {USER_ID} at `)
        expect.truthy(found ~= nil, message)
    end)

    spec.test("an operation with no arguments is applied with none, as a step too", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local fresh = createCoinsGame(createMemoryWorld(), "job-b")
        local bonus = fresh.coins.action({
            name = "Coins.bonus",
            run = function(data)
                return { balance = data.balance + 1 }, data.balance + 1
            end,
        })
        expect.truthy(fresh.playerData.loadAsync(USER_ID).ok, "loaded")
        expect.equal(fresh.playerData.apply(USER_ID, bonus), { ok = true, value = 1, data = { balance = 1 } })
        local given: { number } = {}
        local claim = game.coins.action({
            name = "Coins.claimDaily",
            once = function(): string
                return "daily"
            end,
            run = function(data, ...): ({ balance: number }?, string)
                table.insert(given, select("#", ...))
                if data.balance >= 100 then
                    return nil, "claimed"
                end
                return { balance = data.balance + 100 }, "ok"
            end,
        })
        expect.equal(claim.name, "Coins.claimDaily")
        expect.truthy(game.playerData.loadAsync(USER_ID).ok, "loaded")
        local onces: { string? } = {}
        game.playerData.signals.applied.connect(function(event)
            table.insert(onces, event.once)
        end)
        local steps = game.playerData.applyAll({
            game.playerData.step(USER_ID, claim),
            game.playerData.step(USER_ID, game.earn, 5),
        })
        local results: { unknown } = { "ok", 105 }
        expect.equal(if steps.ok then steps.value else nil, results)
        local again = game.playerData.apply(USER_ID, claim)
        expect.equal(again, { ok = false, reason = "Refused", detail = "claimed" })
        expect.truthy(game.playerData.forPlayer({ UserId = USER_ID }).apply(claim).ok == false, "a bound call, refused")
        -- `run` is given the data and the nil of a missing argument, and `once` names each run.
        for _, count in given do
            expect.truthy(count <= 1, "no argument but the nil the core passes")
        end
        expect.equal(onces, { "daily" }, "the one run that applied")
        expect.equal(world.failures, {})
    end)

    spec.test("uniques are declared once and before the first load", function(expect)
        local game = createCoinsGame(createMemoryWorld(), "job-a")
        local none: Bag = { items = {} }
        local bag = game.playerData.slice({ key = "bag", default = none })
        bag.uniques(function(data)
            return data.items
        end)
        expect.fails(function()
            bag.uniques(function(data)
                return data.items
            end)
        end, "uniques declared twice")
        local box = game.playerData.slice({ key = "box", default = none })
        game.playerData.loadAsync(USER_ID)
        expect.fails(function()
            box.uniques(function(data)
                return data.items
            end)
        end, "uniques declared after the first load")
    end)

    spec.test("a total declared on a slice a move without totals writes is refused at the first load", function(expect)
        local game = createCoinsGame(createMemoryWorld(), "job-a")
        local none: Bag = { items = {} }
        game.playerData.retiredSlice({ key = "oldBag" })
        local bag = game.playerData.slice({
            key = "bag",
            default = none,
            migrations = {
                {
                    label = "renameBag",
                    reads = { oldBag = "retired" },
                    move = function(_: unknown, sources: { [string]: unknown }): unknown
                        return sources.oldBag
                    end,
                },
            },
        })
        bag.total("items", function(_)
            return 0
        end)
        local message = expect.fails(function()
            game.playerData.loadAsync(USER_ID)
        end, "the move would move value uncounted")
        expect.truthy(
            string.find(message, "bag step 1 moves into a slice that declares totals, and declares none", 1, true),
            message
        )
    end)

    spec.test("a definition that still holds totals or uniques is refused", function(expect)
        local game = createCoinsGame(createMemoryWorld(), "job-a")
        local none: Bag = { items = {} }
        local message = expect.fails(function()
            game.playerData.slice({
                key = "old",
                default = none,
                totals = {
                    items = function(): number
                        return 0
                    end,
                },
            })
        end, "totals in the definition")
        expect.truthy(string.find(message, "declare them on its handle", 1, true), message)
        local older = expect.fails(function()
            game.playerData.slice({
                key = "older",
                default = none,
                uniques = function(data: Bag): { [string]: boolean }
                    return data.items
                end,
            })
        end, "uniques in the definition")
        expect.truthy(string.find(older, "declare them on its handle", 1, true), older)
    end)

    spec.test("a misspelt option of a slice or of an operation is refused, not ignored", function(expect)
        local game = createCoinsGame(createMemoryWorld(), "job-a")
        local none: Bag = { items = {} }
        local message = expect.fails(function()
            game.playerData.slice({ key = "typo", default = none, maxBytse = 4000 })
        end, "a slice option nobody declared")
        expect.truthy(string.find(message, `"maxBytse" is not an option`, 1, true), message)
        message = expect.fails(function()
            game.coins.operation({
                name = "Coins.typo",
                categroy = "Shop",
                run = function(data, amount: number)
                    return { balance = data.balance + amount }, amount
                end,
            })
        end, "an operation option nobody declared")
        expect.truthy(string.find(message, `"categroy" is not an option`, 1, true), message)
    end)

    spec.test("the handle's calls reach the instance it came from", function(expect)
        local game = createCoinsGame(createMemoryWorld(), "job-a")
        local seen: { number } = {}
        local stop = game.coins.changed(function(_, new, old)
            table.insert(seen, new.balance - old.balance)
        end)
        game.playerData.loadAsync(USER_ID)
        local raised = game.coins.update(USER_ID, function(data)
            return { balance = data.balance + 3 }
        end)
        expect.equal(if raised.ok then raised.value.balance else nil, 3)
        game.playerData.apply(USER_ID, game.earn, 4)
        stop()
        game.playerData.apply(USER_ID, game.earn, 5)
        expect.equal(seen, { 3, 4 }, "changed heard the update and the operation, until stopped")
    end)
end
