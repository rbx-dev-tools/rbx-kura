local SpecTypes = require("../../../bench/spec/SpecTypes")
local entryKey = require("./entryKey")
local readCounters = require("./readCounters")
local readDeliveries = require("./readDeliveries")
local readDelivery = require("./readDelivery")
local sortedEntries = require("./sortedEntries")

local function stored(seq: unknown): { [string]: unknown }
    return {
        from = "player/u1234567890",
        to = "player/u2345678901",
        seq = seq,
        operation = "Coins.receiveGift",
        args = { amount = 50 },
        amounts = { coins = 50 },
    }
end

return function(spec: SpecTypes.Spec)
    spec.test("a stored entry reads back as a delivery", function(expect)
        local delivery = readDelivery(stored(3))
        expect.truthy(delivery ~= nil, "read")
        if delivery ~= nil then
            expect.equal(delivery.seq, 3)
            expect.equal(delivery.to, "player/u2345678901")
            expect.equal(delivery.amounts, { coins = 50 })
            expect.equal(delivery.args, { amount = 50 })
            expect.equal(delivery.uniques, nil, "no unique item")
        end
    end)

    spec.test("unique item ids come back sorted, and an empty list as none", function(expect)
        local carrying = stored(1)
        carrying.uniques = { "sword-b", "sword-a" }
        local delivery = readDelivery(carrying)
        expect.equal(delivery and delivery.uniques, { "sword-a", "sword-b" })
        carrying.uniques = {}
        local empty = readDelivery(carrying)
        expect.truthy(empty ~= nil and empty.uniques == nil, "empty list")
    end)

    spec.test(
        "the number an entry follows reads back, and one that does not come before it is refused",
        function(expect)
            local first = stored(1800000000246)
            first.after = 0
            local delivery = readDelivery(first)
            expect.equal(delivery and delivery.after, 0, "the first of its pair follows nothing")
            local next = stored(1800000000247)
            next.after = 1800000000246
            local second = readDelivery(next)
            expect.equal(second and second.after, 1800000000246)
            local older = readDelivery(stored(4))
            expect.truthy(older ~= nil and older.after == nil, "an entry of an older build")
            next.after = 1800000000247
            expect.equal(readDelivery(next), nil, "follows itself")
            next.after = 2.5
            expect.equal(readDelivery(next), nil, "a whole number")
            next.after = "1"
            expect.equal(readDelivery(next), nil)
        end
    )

    spec.test("what is not a delivery is refused, whatever wrote it", function(expect)
        expect.equal(readDelivery(nil), nil)
        expect.equal(readDelivery("gift"), nil)
        expect.equal(readDelivery(stored(0)), nil, "sequence numbers start at 1")
        expect.equal(readDelivery(stored(1.5)), nil, "a sequence number is whole")
        expect.equal(readDelivery(stored("3")), nil)
        local noTarget = stored(1)
        noTarget.to = nil
        expect.equal(readDelivery(noTarget), nil)
        local badAmount = stored(1)
        badAmount.amounts = { coins = "fifty" }
        expect.equal(readDelivery(badAmount), nil)
        local badUnique = stored(1)
        badUnique.uniques = { 12 }
        expect.equal(readDelivery(badUnique), nil)
    end)

    spec.test("a zone gives its deliveries by key and leaves the rest out", function(expect)
        local zone = { ["player/u2345678901#1"] = stored(1), junk = { seq = "x" }, [7] = stored(2) }
        local deliveries = readDeliveries(zone)
        expect.truthy(deliveries["player/u2345678901#1"] ~= nil, "the delivery")
        expect.equal(deliveries.junk, nil)
        local count = 0
        for _ in deliveries do
            count += 1
        end
        expect.equal(count, 1)
        expect.equal(readDeliveries(nil), {})
        expect.equal(readDeliveries("outbox"), {})
    end)

    spec.test("counters keep the numbers by partner and give a table of their own", function(expect)
        local zone = { ["player/u1"] = 3, ["player/u2"] = "4", [5] = 6 }
        local counters = readCounters(zone)
        expect.equal(counters, { ["player/u1"] = 3 })
        counters["player/u1"] = 9
        expect.equal(zone["player/u1"], 3, "the zone is not changed")
        expect.equal(readCounters(nil), {})
    end)

    spec.test("the key of an entry is its partner and its sequence number", function(expect)
        expect.equal(entryKey("player/u2345678901", 3), "player/u2345678901#3")
        expect.equal(entryKey("world/wchest", 12), "world/wchest#12")
    end)

    spec.test("entries are handled by partner, then in sequence", function(expect)
        local function entry(to: string, seq: number)
            local delivery = readDelivery(stored(seq))
            assert(delivery ~= nil, "no delivery")
            delivery.to = to
            return delivery
        end
        local outbox = {
            a = entry("player/u2", 2),
            b = entry("player/u1", 10),
            c = entry("player/u2", 1),
            d = entry("player/u1", 9),
        }
        local order: { string } = {}
        for _, delivery in sortedEntries(outbox, true) do
            table.insert(order, `{delivery.to}#{delivery.seq}`)
        end
        expect.equal(order, { "player/u1#9", "player/u1#10", "player/u2#1", "player/u2#2" })
    end)
end
