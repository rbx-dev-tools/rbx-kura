-- The handle of a slice (requirements A2, A16): the calls that take a function of its data, the
-- refusal of a misspelt option, and a move into a slice with an amount that declares no totals.
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")

type Bag = { items: { [string]: boolean } }

local USER_ID = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a slice declared after the first load raises as late, naming the slice and the load", function(expect)
        local game = createCoinsGame(createMemoryWorld(), "job-a")
        game.store.loadAsync(USER_ID)
        local message = expect.fails(function()
            game.store.slice({ key = "pets", default = { count = 0 } })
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
        expect.truthy(fresh.store.loadAsync(USER_ID).ok, "loaded")
        expect.equal(fresh.store.apply(USER_ID, bonus), { ok = true, value = 1, data = { balance = 1 } })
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
        expect.truthy(game.store.loadAsync(USER_ID).ok, "loaded")
        local onces: { string? } = {}
        game.store.signals.applied.connect(function(event)
            table.insert(onces, event.once)
        end)
        local steps = game.store.applyAll({
            game.store.step(USER_ID, claim),
            game.store.step(USER_ID, game.earn, 5),
        })
        local results: { unknown } = { "ok", 105 }
        expect.equal(if steps.ok then steps.value else nil, results)
        local again = game.store.apply(USER_ID, claim)
        expect.equal(again, { ok = false, reason = "Refused", detail = "claimed" })
        expect.truthy(game.store.forPlayer({ UserId = USER_ID }).apply(claim).ok == false, "a bound call, refused")
        -- `run` is given the data and the nil of a missing argument, and `once` names each run.
        for _, count in given do
            expect.truthy(count <= 1, "no argument but the nil the core passes")
        end
        expect.equal(onces, { "daily" }, "the one run that applied")
        expect.equal(world.failures, {})
    end)

    spec.test(
        "an amount declared on a slice a move without totals writes is refused at the first load",
        function(expect)
            local game = createCoinsGame(createMemoryWorld(), "job-a")
            local none: Bag = { items = {} }
            game.store.retiredSlice({ key = "oldBag" })
            game.store.slice<<Bag>>({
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
                valuables = {
                    items = function(_: Bag): number
                        return 0
                    end,
                },
            })
            local message = expect.fails(function()
                game.store.loadAsync(USER_ID)
            end, "the move would move value uncounted")
            expect.truthy(
                string.find(
                    message,
                    "bag step 1 moves into a slice that declares amounts, and declares no totals",
                    1,
                    true
                ),
                message
            )
        end
    )

    spec.test("a misspelt option of a slice or of an operation is refused, not ignored", function(expect)
        local game = createCoinsGame(createMemoryWorld(), "job-a")
        local none: Bag = { items = {} }
        local message = expect.fails(function()
            game.store.slice({ key = "typo", default = none, maxBytse = 4000 })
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
        game.store.loadAsync(USER_ID)
        local raised = game.coins.update(USER_ID, function(data)
            return { balance = data.balance + 3 }
        end)
        expect.equal(if raised.ok then raised.value.balance else nil, 3)
        game.store.apply(USER_ID, game.earn, 4)
        stop()
        game.store.apply(USER_ID, game.earn, 5)
        expect.equal(seen, { 3, 4 }, "changed heard the update and the operation, until stopped")
    end)
end
