-- Operations on a session's memory (requirements A1, A3, A4): what counts as value leaving, the
-- all-or-nothing of several steps, and the events they produce.
local KuraTypes = require("../../KuraTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local asTable = require("../../libraries/asTable")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local exhaustiveMatch = require("../../libraries/exhaustiveMatch")

type Bag = { items: { [string]: boolean } }

local USER_ID = 1234567890
local KEY = "u1234567890"

return function(spec: SpecTypes.Spec)
    spec.test("an operation that lowers a total needs value free to move; one that raises it does not", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        game.store.loadAsync(USER_ID)
        game.store.apply(USER_ID, game.earn, 20)
        local events: { KuraTypes.Applied } = {}
        game.store.signals.applied.connect(function(event: KuraTypes.Applied)
            table.insert(events, event)
        end)
        world.failNext("UpdateAsync", KEY, "before")
        game.store.saveAsync(USER_ID)

        local spent = game.store.apply(USER_ID, game.spend, 5)
        expect.equal(if spent.ok then "ok" else spent.reason, "NotConfirmed")
        expect.equal(game.balance(USER_ID), 20, "nothing changed")
        expect.truthy(game.store.apply(USER_ID, game.earn, 1).ok)
        expect.equal(#events, 1, "a refused operation produces no event")
        expect.equal(events[1].deltas, { coins = 1 }, "the amount is measured, not declared")
        expect.equal(events[1].operation, "Coins.earn")
    end)

    spec.test("steps are all or nothing, and a unique item that changes slice has not left", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local function held(data: Bag): { [string]: boolean }
            return data.items
        end
        local none: Bag = { items = {} }
        local bag = game.store.slice<<Bag>>({ key = "bag", default = none, valuables = { items = held } })
        local bank = game.store.slice<<Bag>>({ key = "bank", default = none, valuables = { items = held } })
        local function put(data: Bag, id: string): (Bag?, boolean)
            if data.items[id] then
                return nil, false
            end
            local items = table.clone(data.items)
            items[id] = true
            return { items = items }, true
        end
        local function take(data: Bag, id: string): (Bag?, boolean)
            if not data.items[id] then
                return nil, false
            end
            local items = table.clone(data.items)
            items[id] = nil
            return { items = items }, true
        end
        local putInBag = bag.operation({ name = "Bag.put", run = put })
        local takeFromBag = bag.operation({ name = "Bag.take", run = take })
        local putInBank = bank.operation({ name = "Bank.put", run = put })
        local store = game.store
        store.loadAsync(USER_ID)
        store.apply(USER_ID, putInBag, "sword-1")

        -- Value cannot move: the save failed.
        world.failNext("UpdateAsync", KEY, "before")
        store.saveAsync(USER_ID)
        local dropped = store.apply(USER_ID, takeFromBag, "sword-1")
        expect.equal(if dropped.ok then "ok" else dropped.reason, "NotConfirmed", "dropping a unique item moves value")
        local moved = store.applyAll({
            store.step(USER_ID, takeFromBag, "sword-1"),
            store.step(USER_ID, putInBank, "sword-1"),
        })
        expect.truthy(moved.ok, "moving it inside the record is not")
        local inBank = store.read(USER_ID, bank)
        expect.equal(if inBank then inBank.items else nil, { ["sword-1"] = true })

        local half = store.applyAll({
            store.step(USER_ID, putInBag, "shield-2"),
            store.step(USER_ID, putInBank, "sword-1"),
        })
        expect.equal(if half.ok then "ok" else half.reason, "Refused", "the second step refuses")
        local inBag = store.read(USER_ID, bag)
        expect.equal(if inBag then inBag.items else nil, {}, "so the first was not kept")

        local other = store.applyAll({
            store.step(USER_ID, putInBag, "a"),
            store.step(2345678901, putInBag, "b"),
        })
        expect.equal(if other.ok then "ok" else other.reason, "SeveralRecords")
    end)

    spec.test("an operation that raises three calls deep is refused with its own stack", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local function checkAmount(amount: number): number
            if amount ~= amount then
                error("the amount is not a number", 0)
            end
            return amount
        end
        local function priceOf(amount: number): number
            return checkAmount(amount) * 2
        end
        local double = game.coins.operation({
            name = "Coins.double",
            run = function(data: { balance: number }, amount: number): ({ balance: number }?, number)
                local price = priceOf(amount)
                return { balance = data.balance + price }, price
            end,
        })
        game.store.loadAsync(USER_ID)
        local raised = game.store.apply(USER_ID, double, 0 / 0)
        expect.equal(if raised.ok then "ok" else raised.reason, "Raised")
        local detail: unknown = if raised.ok then nil else raised.detail
        local fields = asTable(detail)
        local traceback = if fields ~= nil then fields.traceback else nil
        expect.truthy(type(traceback) == "string", "the detail holds the traceback")
        if type(traceback) == "string" then
            expect.truthy(string.find(traceback, "the amount is not a number", 1, true) == 1, traceback)
            expect.truthy(string.find(traceback, "checkAmount", 1, true) ~= nil, traceback)
            expect.truthy(string.find(traceback, "priceOf", 1, true) ~= nil, traceback)
        end
        expect.equal(game.balance(USER_ID), 0, "nothing changed")
        expect.equal(#world.failures, 1, "reported once")
    end)

    spec.test("apply and applyAll answer the value they left, frozen, and refusals answer none", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local store = game.store
        local empty: Bag = { items = {} }
        local bag = store.slice({ key = "bag", default = empty })
        local put = bag.operation({
            name = "Bag.put",
            run = function(data, id: string)
                local items = table.clone(data.items)
                items[id] = true
                return { items = items }, id
            end,
        })
        store.loadAsync(USER_ID)
        local added = store.apply(USER_ID, put, "sword-1")
        expect.truthy(added.ok)
        if added.ok then
            expect.equal(added.value, "sword-1", "the result of `run`")
            expect.equal(added.data, { items = { ["sword-1"] = true } }, "the value it left")
            expect.truthy(added.data == store.read(USER_ID, bag), "the very table `read` answers")
            expect.truthy(table.isfrozen(added.data), "frozen")
        end
        local refused = store.apply(USER_ID, game.spend, 5)
        local refusedFields = asTable(refused)
        expect.equal(refusedFields and refusedFields.data, nil, "a refusal carries no value")
        local absent = asTable(store.apply(9876543210, put, "x"))
        expect.equal(absent and absent.data, nil, "nor a record not loaded")

        local both = store.applyAll({
            store.step(USER_ID, game.earn, 3),
            store.step(USER_ID, put, "shield-2"),
            store.edit(USER_ID, game.coins, function(data: { balance: number }): { balance: number }
                return { balance = data.balance * 2 }
            end),
        })
        expect.truthy(both.ok)
        if both.ok then
            expect.equal(both.value[1], 3)
            expect.equal(both.data[1], { balance = 6 }, "a step answers its slice as every step left it")
            expect.equal(both.data[2], { items = { ["sword-1"] = true, ["shield-2"] = true } })
            expect.equal(both.data[3], { balance = 6 })
        end
    end)

    spec.test("changed and applied carry the arguments of the operation and the value it left", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local store = game.store
        store.loadAsync(USER_ID)
        local told: { { operation: string?, args: unknown, new: unknown } } = {}
        game.coins.changed(function(_, new, _, operation, args)
            table.insert(told, { operation = operation, args = args, new = new })
        end)
        local events: { KuraTypes.Applied } = {}
        store.signals.applied.connect(function(event: KuraTypes.Applied)
            table.insert(events, event)
        end)
        store.apply(USER_ID, game.earn, 7)
        game.coins.update(USER_ID, function(data)
            return { balance = data.balance + 1 }
        end)
        store.applyAll({ store.step(USER_ID, game.earn, 2), store.step(USER_ID, game.spend, 4) })
        expect.equal(told[1], { operation = "Coins.earn", args = 7, new = { balance = 7 } })
        expect.equal(told[2], { new = { balance = 8 } }, "a plain update has no operation and no arguments")
        expect.equal(told[3], { operation = "Coins.spend", args = 4, new = { balance = 6 } }, "the last step, once")
        expect.equal(#told, 3)
        expect.equal(#events, 3, "one event per operation")
        expect.equal(events[1].args, 7)
        expect.equal(events[1].data, { balance = 7 })
        expect.equal(events[2].data, { balance = 10 }, "each event the value its step left")
        expect.equal(events[3].args, 4)
        expect.equal(events[3].data, { balance = 6 })
    end)

    spec.test("a refusal of applyAll names the step, its operation, and why, typed by its cause", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local store = game.store
        local function causeOf(result: KuraTypes.StepsResult): string
            if result.ok then
                return "ok"
            end
            local step = result.step
            if step == nil then
                return `whole {result.reason}`
            end
            local cause = step.cause
            local what = `{step.index} {step.operation or "update"} {step.slice} {result.reason}`
            if cause.kind == "refused" then
                return `{what} refused {tostring(cause.result)}`
            elseif cause.kind == "failed" then
                return `{what} failed {cause.failure.message}`
            elseif cause.kind == "invalid" then
                return `{what} invalid {#cause.message > 0}`
            elseif cause.kind == "rule" then
                return `{what} rule`
            else
                return exhaustiveMatch(cause.kind)
            end
        end
        local broken = game.coins.operation({
            name = "Coins.broken",
            run = function(_, _: number): ({ balance: number }?, number)
                error("broken on purpose", 0)
            end,
        })
        local score = store.slice({
            key = "score",
            default = { points = 0 },
            validate = function(value: unknown): boolean
                local fields = asTable(value)
                return fields ~= nil and type(fields.points) == "number" and fields.points >= 0
            end,
        })
        local negative = score.operation({
            name = "Score.negative",
            run = function(_, amount: number)
                return { points = -amount }, amount
            end,
        })
        game.coins.allow(function(request)
            return if request.operation == nil then "Closed" else nil
        end)
        expect.equal(causeOf(store.applyAll({ store.step(USER_ID, game.earn, 1) })), "whole NotLoaded")
        store.loadAsync(USER_ID)
        local function earnThen(second: KuraTypes.Step): string
            return causeOf(store.applyAll({ store.step(USER_ID, game.earn, 5), second }))
        end
        expect.equal(earnThen(store.step(USER_ID, game.spend, 50)), "2 Coins.spend coins Refused refused 5")
        expect.equal(earnThen(store.step(USER_ID, broken, 1)), "2 Coins.broken coins Raised failed broken on purpose")
        expect.equal(earnThen(store.step(USER_ID, negative, 1)), "2 Score.negative score Invalid invalid true")
        local edited = earnThen(store.edit(USER_ID, game.coins, function(data: { balance: number })
            return { balance = data.balance + 1 }
        end))
        expect.equal(edited, "2 update coins Closed rule", "an update step refused by an allow hook")
        expect.equal(game.balance(USER_ID), 0, "nothing changed")
        expect.equal(#world.failures, 1, "the raise is reported")
    end)
end
