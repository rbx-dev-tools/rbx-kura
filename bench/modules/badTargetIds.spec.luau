-- Every public call that takes the id of another player refuses an id no player can have with
-- "Invalid", never raises, and writes nothing (`host.checkTarget`). The ids are what a client
-- can send: 0, a negative one, a fraction, NaN, infinity, a number as a string, nothing.
local KuraTypes = require("../../src/KuraTypes")
local SpecTypes = require("../spec/SpecTypes")
local createDrops = require("../../modules/drops/createDrops")
local createGifts = require("../../modules/gifts/createGifts")
local createInbox = require("../../modules/inbox/createInbox")
local createMemoryWorld = require("../../src/testing/createMemoryWorld")
local createOrders = require("../../modules/orders/createOrders")
local createReceipts = require("../../modules/receipts/createReceipts")
local createStore = require("../../src/core/store/createStore")
local createTransactions = require("../../modules/transactions/createTransactions")

local USER, PRODUCT = 1234567890, 601

type Bag = { coins: number, items: { [string]: boolean } }

local BAD: { { label: string, id: unknown } } = {
    { label = "0", id = 0 },
    { label = "-5", id = -5 },
    { label = "1.5", id = 1.5 },
    { label = "NaN", id = 0 / 0 },
    { label = "math.huge", id = math.huge },
    { label = '"123"', id = "123" },
    { label = "nil", id = nil },
    { label = "13 digits", id = 1234567890123 },
}

local function setUp(isStudio: boolean?)
    local world = createMemoryWorld()
    local services = table.clone(world.server("a"))
    services.server = table.clone(services.server)
    services.server.isStudio = isStudio == true
    local store = createStore({ services = services, storeName = "spec" })
    local bag = store.slice<<Bag>>({ key = "bag", default = { coins = 50, items = { sword = true } } })
    local give = bag.operation({
        name = "Bag.give",
        run = function(data, amount: number): (Bag?, nil)
            data.coins -= amount
            return data, nil
        end,
    })
    local take = bag.operation({
        name = "Bag.take",
        run = function(data, amount: number): (Bag?, nil)
            data.coins += amount
            return data, nil
        end,
    })
    local mark = bag.operation({
        name = "Bag.mark",
        run = function(data, _: number): (Bag?, nil)
            return data, nil
        end,
    })
    local receipts = createReceipts(store)
    local inbox = createInbox(store)
    local gift = inbox.transfer({ name = "Bag.gift", debit = give, credit = take })
    local gifts = createGifts(store, receipts, inbox)
    gifts.product(PRODUCT, gift, function()
        return 1
    end)
    local drops = createDrops(store, inbox)
    local item = drops.kind({ name = "Bag.item", drop = mark, restore = mark, transfer = gift })
    local orders = createOrders(store)
    local transactions = createTransactions(store)
    assert(store.loadAsync(USER).ok, "loaded")
    assert(drops.drop(USER, item, "sword", 0).ok, "dropped")
    local name = store.nameOf(USER)
    return {
        store = store,
        bag = bag,
        take = take,
        give = give,
        gift = gift,
        inbox = inbox,
        gifts = gifts,
        drops = drops,
        orders = orders,
        transactions = transactions,
        stored = function(): unknown
            return world.stored(name.store, name.key)
        end,
    }
end

local function reasonOf(result: unknown): string
    local answer = result :: { ok: boolean, reason: string? }
    return if answer.ok then "ok" else answer.reason or "?"
end

return function(spec: SpecTypes.Spec)
    spec.test("a Studio test player's negative id is accepted in Studio and refused on a live server", function(expect)
        local studio, live = setUp(true), setUp(false)
        local sent = studio.inbox.send(USER, -2, studio.gift, 10)
        local result = sent.result()
        expect.truthy(result == nil or result.ok, "accepted in Studio")
        expect.equal(studio.store.read(USER, studio.bag), { coins = 40, items = { sword = true } })
        expect.equal(studio.gifts.prepareAsync(USER, -2, PRODUCT).ok, true)
        expect.equal(reasonOf(live.inbox.send(USER, -2, live.gift, 10).result()), "Invalid")
        expect.equal(reasonOf(live.gifts.prepareAsync(USER, -2, PRODUCT)), "Invalid")
        for _, bad in BAD do
            if bad.label ~= "-5" then
                local id = bad.id :: KuraTypes.Id
                expect.equal(reasonOf(studio.inbox.send(USER, id, studio.gift, 10).result()), "Invalid", bad.label)
            end
        end
    end)

    spec.test("a bad id of another player is answered Invalid by every call, with nothing written", function(expect)
        local game = setUp()
        local before = game.stored()
        for _, bad in BAD do
            local id = bad.id :: KuraTypes.Id
            local calls: { [string]: () -> unknown } = {
                send = function()
                    return game.inbox.send(USER, id, game.gift, 10).result()
                end,
                prepareAsync = function()
                    return game.gifts.prepareAsync(USER, id, PRODUCT)
                end,
                pickUp = function()
                    return game.drops.pickUp(id, "sword").result()
                end,
                transact = function()
                    local steps = {
                        game.transactions.step(USER, game.give, 1),
                        game.transactions.step(id, game.take, 1),
                    }
                    return game.transactions.transact(steps).result()
                end,
                applyAsync = function()
                    return game.orders.applyAsync(id, "t1", game.take, 1, { by = "support" })
                end,
                holdAsync = function()
                    return game.orders.holdAsync(id, "t2", { by = "support" })
                end,
                liftAsync = function()
                    return game.orders.liftAsync(id, "t3", { by = "support" })
                end,
                refundAsync = function()
                    return game.orders.refundAsync(id, "p1", game.give, 1, { by = "support" })
                end,
                listAsync = function()
                    return game.orders.listAsync(id)
                end,
            }
            for name, call in calls do
                expect.equal(reasonOf(call()), "Invalid", `{name} of {bad.label}`)
            end
        end
        expect.equal(game.store.read(USER, game.bag), { coins = 50, items = { sword = true } })
        expect.equal(game.inbox.outgoing(USER), {})
        expect.equal(game.drops.onGround(), { sword = USER })
        expect.equal(game.stored(), before, "nothing written")
    end)
end
