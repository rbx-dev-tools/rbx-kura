local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local Transactions = require("../../../../modules/transactions")
local asTable = require("../../../../src/libraries/asTable")
local readRecord = require("../../../../src/core/record/readRecord")
local tradeChanges = require("./tradeChanges")
local writeRecord = require("../../../../src/core/record/writeRecord")

type Bag = { coins: number, swords: { [string]: boolean } }

local SELLER, BUYER = 1234567890, 1234567891
local ID = "old-server.1"

-- The buyer's record as version 1 left it when its server stopped: 100 coins, and in the middle
-- of a trade whose commit is in the decision store `TradeDecisions`, the step "Bag.buy" waiting.
local function leftByVersionOne(world: Testing.MemoryWorld)
    local store = Kura.createStore({ services = world.server("old-server"), storeName = "mygame" })
    local bag = store.slice<<Bag>>({ key = "bag", default = { coins = 0, swords = {} } })
    local loaded = store.loadAsync(BUYER)
    assert(loaded.ok, "not loaded")
    local buyer = loaded.value.record
    bag.update(BUYER, function(): Bag
        return { coins = 100, swords = {} }
    end)
    store.releaseAsync(loaded.value)
    local name = store.nameOf(BUYER)
    local record = readRecord(world.stored(name.store, name.key))
    assert(record ~= nil, "no record")
    local seller = (string.gsub(buyer, tostring(BUYER), tostring(SELLER)))
    local participants = { seller, buyer }
    record.zones.tx = {
        pending = {
            id = ID,
            participants = participants,
            steps = { { operation = "Bag.buy", args = { sword = "sword-1", price = 30 } } },
            slices = { "bag" },
            by = "old-server",
            at = 0,
        },
        resolved = {},
        count = 0,
    }
    world.put(name.store, name.key, writeRecord(record))
    world.put("TradeDecisions", ID, {
        state = "committed",
        participants = participants,
        acknowledged = {},
        by = "old-server",
        at = 0,
    })
end

return function(spec: SpecTypes.Spec)
    spec.test("version 2 runs a step version 1 stored, through the same decision store", function(expect)
        local world = Testing.createMemoryWorld()
        leftByVersionOne(world)
        local store = Kura.createStore({ services = world.server("new-server"), storeName = "mygame" })
        local game = tradeChanges(store)
        expect.truthy(store.loadAsync(BUYER).ok, "the record loads")
        expect.equal(store.read(BUYER, game.bag), { coins = 70, swords = { ["sword-1"] = true } })
        expect.equal(world.failures, {})
    end)

    spec.test("a renamed operation leaves the record unable to load", function(expect)
        local world = Testing.createMemoryWorld()
        leftByVersionOne(world)
        local store = Kura.createStore({ services = world.server("new-server"), storeName = "mygame" })
        local bag = store.slice<<Bag>>({ key = "bag", default = { coins = 0, swords = {} } })
        bag.operation({
            name = "Bag.purchase",
            run = function(data, _: { sword: string, price: number }): (Bag?, string?)
                return data, nil
            end,
        })
        Transactions.create(store, { storeName = "TradeDecisions" })
        expect.equal(store.loadAsync(BUYER).ok, false, "every load fails until the old name is back")
        expect.equal(world.counts["transactions.stuck"], 1)
    end)

    spec.test("another decision store is not noticed: the load aborts a committed trade", function(expect)
        local world = Testing.createMemoryWorld()
        leftByVersionOne(world)
        -- The same game, its decisions moved: nothing tells it the trade was decided elsewhere.
        local store = Kura.createStore({ services = world.server("new-server"), storeName = "mygame" })
        local bag = store.slice<<Bag>>({ key = "bag", default = { coins = 0, swords = {} } })
        bag.operation({
            name = "Bag.buy",
            run = function(data, deal: { sword: string, price: number }): (Bag?, string?)
                data.coins -= deal.price
                data.swords[deal.sword] = true
                return data, nil
            end,
        })
        Transactions.create(store, { storeName = "OtherDecisions" })
        expect.truthy(store.loadAsync(BUYER).ok)
        expect.equal(store.read(BUYER, bag), { coins = 100, swords = {} }, "the buyer never gets the sword")
        local kept: { [unknown]: unknown } = asTable(world.stored("TradeDecisions", ID)) or {}
        expect.equal(kept.state, "committed", "while the seller's next load applies the sale")
    end)
end
