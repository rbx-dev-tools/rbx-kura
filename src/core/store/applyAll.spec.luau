-- Operations on a session's memory (requirements A1, A3, A4): what counts as value leaving, the
-- all-or-nothing of several steps, and the events they produce.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")

type Bag = { items: { [string]: boolean } }

local USER_ID = 1234567890
local KEY = "u1234567890"

return function(spec: SpecTypes.Spec)
    spec.test("an operation that lowers a total needs the exits open; one that raises it does not", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        game.playerData.loadAsync(USER_ID)
        game.playerData.apply(USER_ID, game.earn, 20)
        local events: { PlayerDataTypes.Applied } = {}
        game.playerData.signals.applied.connect(function(event: PlayerDataTypes.Applied)
            table.insert(events, event)
        end)
        world.failNext("UpdateAsync", KEY, "before")
        game.playerData.saveAsync(USER_ID)

        local spent = game.playerData.apply(USER_ID, game.spend, 5)
        expect.equal(if spent.ok then "ok" else spent.reason, "Frozen")
        expect.equal(game.balance(USER_ID), 20, "nothing changed")
        expect.truthy(game.playerData.apply(USER_ID, game.earn, 1).ok)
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
        local bag = game.playerData.slice({ key = "bag", default = none, uniques = held })
        local bank = game.playerData.slice({ key = "bank", default = none, uniques = held })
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
        local putInBag = game.playerData.operation({ name = "Bag.put", slice = bag, run = put })
        local takeFromBag = game.playerData.operation({ name = "Bag.take", slice = bag, run = take })
        local putInBank = game.playerData.operation({ name = "Bank.put", slice = bank, run = put })
        local playerData = game.playerData
        playerData.loadAsync(USER_ID)
        playerData.apply(USER_ID, putInBag, "sword-1")

        -- Value is frozen: the save failed.
        world.failNext("UpdateAsync", KEY, "before")
        playerData.saveAsync(USER_ID)
        local dropped = playerData.apply(USER_ID, takeFromBag, "sword-1")
        expect.equal(if dropped.ok then "ok" else dropped.reason, "Frozen", "dropping a unique item is an exit")
        local moved = playerData.applyAll({
            playerData.step(USER_ID, takeFromBag, "sword-1"),
            playerData.step(USER_ID, putInBank, "sword-1"),
        })
        expect.truthy(moved.ok, "moving it inside the record is not")
        local inBank = playerData.read(USER_ID, bank)
        expect.equal(if inBank then inBank.items else nil, { ["sword-1"] = true })

        local half = playerData.applyAll({
            playerData.step(USER_ID, putInBag, "shield-2"),
            playerData.step(USER_ID, putInBank, "sword-1"),
        })
        expect.equal(if half.ok then "ok" else half.reason, "Refused", "the second step refuses")
        local inBag = playerData.read(USER_ID, bag)
        expect.equal(if inBag then inBag.items else nil, {}, "so the first was not kept")

        local other = playerData.applyAll({
            playerData.step(USER_ID, putInBag, "a"),
            playerData.step(2345678901, putInBag, "b"),
        })
        expect.equal(if other.ok then "ok" else other.reason, "SeveralRecords")
    end)
end
