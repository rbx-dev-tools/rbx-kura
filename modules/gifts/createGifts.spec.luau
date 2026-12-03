-- The gifts module on the real core, through the receipt bench: the receiver chosen before the
-- prompt, saved, and credited once whether online here, on another server or offline; the
-- giver's receipt granted once; the refusals that change nothing.
local GiftTypes = require("./GiftTypes")
local Kura = require("./roblox_packages/Kura")
local KuraTypes = require("../../src/KuraTypes")
local ModuleBenchTypes = require("../../bench/modules/ModuleBenchTypes")
local ReceiptBenchFormat = require("../../bench/modules/ReceiptBenchFormat")
local SpecTypes = require("../../bench/spec/SpecTypes")
local createGifts = require("./createGifts")
local createInbox = require("../inbox/createInbox")
local createReceiptBench = require("../../bench/modules/createReceiptBench")

local GIVER = ReceiptBenchFormat.USER
local FRIEND, OTHER = 1234567891, 1234567892
-- The gift product, and the gems one purchase of it sends.
local GIFT, GEMS = 601, 100

type Gems = { count: number }

type GiftServer = {
    server: ModuleBenchTypes.ReceiptBenchServer,
    gifts: GiftTypes.Gifts,
    gems: (id: number) -> number?,
    -- How many times the grant built the arguments of a send.
    built: { count: number },
    -- Removes the gift product.
    unbind: () -> (),
}

local function giftServer(bench: ModuleBenchTypes.ReceiptBench, job: string): GiftServer
    local server = bench.server(job)
    local store = server.store
    local gems = store.slice({ key = "gems", default = { count = 0 } })
    -- The buyer paid Robux: the debit moves nothing.
    local give = gems.operation({
        name = "Gems.give",
        run = function(data: Gems, _: { amount: number }): (Gems?, nil)
            return data, nil
        end,
    })
    local receive = gems.operation({
        name = "Gems.receive",
        run = function(data: Gems, gift: { amount: number }): (Gems?, nil)
            return { count = data.count + gift.amount }, nil
        end,
    })
    local inbox = createInbox(store)
    local transfer = inbox.transfer({ name = "Gems.gift", debit = give, credit = receive })
    local gifts = createGifts(store, server.receipts, inbox)
    local built = { count = 0 }
    local unbind = gifts.product(GIFT, transfer, function(_, _): { amount: number }
        built.count += 1
        return { amount = GEMS }
    end)
    return {
        server = server,
        gifts = gifts,
        gems = function(id: number): number?
            local held = store.read(id, gems)
            return held and held.count
        end,
        built = built,
        unbind = unbind,
    }
end

return function(spec: SpecTypes.Spec)
    spec.test("an offline receiver gets the gift once, at a load on another server", function(expect)
        local bench = createReceiptBench()
        local a = giftServer(bench, "a")
        expect.truthy(a.server.load(GIVER))
        local ready = a.gifts.prepareAsync(GIVER, FRIEND, GIFT)
        expect.equal(ready.ok, true, "the intent is saved before the prompt")
        expect.equal(a.gifts.intended(GIVER, GIFT), FRIEND)
        expect.equal(a.server.receipts.processAsync(bench.receipt("g1", GIFT)), "PurchaseGranted")
        expect.equal(a.server.receipts.processAsync(bench.receipt("g1", GIFT)), "PurchaseGranted", "a replay")
        expect.equal(a.built.count, 1, "the replayed receipt sends nothing")
        expect.equal(a.gifts.intended(GIVER, GIFT), nil, "the intent went with the gift")
        bench.world.advance(60)
        local b = giftServer(bench, "b")
        expect.truthy(b.server.load(FRIEND))
        expect.equal(b.gems(FRIEND), GEMS, "credited once")
        expect.equal(a.gems(GIVER), 0, "the giver gets nothing")
    end)

    spec.test("a receiver online on another server is credited there", function(expect)
        local bench = createReceiptBench()
        local a, b = giftServer(bench, "a"), giftServer(bench, "b")
        expect.truthy(b.server.load(FRIEND))
        expect.truthy(a.server.load(GIVER))
        expect.equal(a.gifts.prepareAsync(GIVER, FRIEND, GIFT).ok, true)
        expect.equal(a.server.receipts.processAsync(bench.receipt("g1", GIFT)), "PurchaseGranted")
        bench.world.advance(600)
        expect.equal(b.gems(FRIEND), GEMS)
    end)

    spec.test("the intent saved before a crash grants the receipt on the next server", function(expect)
        local bench = createReceiptBench()
        local a = giftServer(bench, "a")
        expect.truthy(a.server.load(GIVER))
        expect.equal(a.gifts.prepareAsync(GIVER, FRIEND, GIFT).ok, true)
        bench.world.stop("a")
        local b = giftServer(bench, "b")
        expect.truthy(b.server.load(GIVER), "the record is taken over")
        expect.equal(b.gifts.intended(GIVER, GIFT), FRIEND, "the intent was in the key")
        expect.equal(b.server.receipts.processAsync(bench.receipt("g1", GIFT)), "PurchaseGranted")
        expect.truthy(b.server.load(FRIEND))
        bench.world.advance(600)
        expect.equal(b.gems(FRIEND), GEMS)
    end)

    spec.test("a receipt with no receiver chosen grants nothing until one is", function(expect)
        local bench = createReceiptBench()
        local a = giftServer(bench, "a")
        expect.truthy(a.server.load(GIVER))
        expect.equal(a.server.receipts.processAsync(bench.receipt("g1", GIFT)), "NotProcessedYet")
        expect.equal(a.built.count, 0)
        expect.equal(a.gifts.prepareAsync(GIVER, FRIEND, GIFT).ok, true)
        expect.equal(a.server.receipts.processAsync(bench.receipt("g1", GIFT)), "PurchaseGranted")
        expect.equal(a.built.count, 1)
    end)

    spec.test("a newer intent for the product replaces the one before", function(expect)
        local bench = createReceiptBench()
        local a = giftServer(bench, "a")
        expect.truthy(a.server.load(GIVER))
        expect.truthy(a.server.load(FRIEND))
        expect.truthy(a.server.load(OTHER))
        expect.equal(a.gifts.prepareAsync(GIVER, FRIEND, GIFT).ok, true)
        expect.equal(a.gifts.prepareAsync(GIVER, OTHER, GIFT).ok, true)
        expect.equal(a.server.receipts.processAsync(bench.receipt("g1", GIFT)), "PurchaseGranted")
        bench.world.advance(600)
        expect.equal(a.gems(OTHER), GEMS)
        expect.equal(a.gems(FRIEND), 0)
    end)

    spec.test("a refused intent changes nothing, and a product not sold as a gift raises", function(expect)
        local bench = createReceiptBench()
        local a = giftServer(bench, "a")
        local open = false
        Kura.internal.hostOf(a.server.store).register({
            name = "spec-switches",
            zones = {},
            allow = function(_: KuraTypes.Session, channel: string): KuraTypes.BlockReason?
                return if channel == "gifts" and not open then "Closed" else nil
            end,
        })
        local refused = a.gifts.prepareAsync(GIVER, FRIEND, GIFT)
        expect.equal(not refused.ok and refused.reason, "NotLoaded")
        expect.truthy(a.server.load(GIVER))
        local same = a.gifts.prepareAsync(GIVER, GIVER, GIFT)
        expect.equal(not same.ok and same.reason, "SameRecord")
        local closed = a.gifts.prepareAsync(GIVER, FRIEND, GIFT)
        expect.equal(not closed.ok and closed.reason, "Closed")
        expect.equal(a.gifts.intended(GIVER, GIFT), nil)
        expect.equal(a.server.saves(), 0, "nothing was saved")
        expect.equal(pcall(a.gifts.prepareAsync, GIVER, FRIEND, 999), false)
        open = true
        expect.equal(a.gifts.prepareAsync(GIVER, FRIEND, GIFT).ok, true)
    end)

    spec.test("the cleanup of a product unbinds its receipt", function(expect)
        local bench = createReceiptBench()
        local a = giftServer(bench, "a")
        expect.equal(a.server.receipts.products(), { GIFT })
        a.unbind()
        expect.equal(a.server.receipts.products(), {})
        expect.truthy(a.server.load(GIVER))
        expect.equal(pcall(a.gifts.prepareAsync, GIVER, FRIEND, GIFT), false, "no longer sold as a gift")
    end)
end
