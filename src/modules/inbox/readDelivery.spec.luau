local SpecTypes = require("../../../bench/spec/SpecTypes")
local entryKey = require("./entryKey")
local readCounters = require("./readCounters")
local readDeliveries = require("./readDeliveries")
local readDelivery = require("./readDelivery")
local sortedEntries = require("./sortedEntries")
local splitKey = require("./splitKey")
local storedDelivery = require("./storedDelivery")

local SOURCE = "player/u1234567890"
local TARGET = "player/u2345678901"

local function stored(): { [string]: unknown }
    return {
        operation = "Coins.receiveGift",
        args = { amount = 50 },
        amounts = { coins = 50 },
    }
end

-- The entry as the target's inbox holds it, under the key "<source>#<seq>".
local function incoming(value: unknown, seq: unknown)
    return readDelivery(value, `{SOURCE}#{seq}`, TARGET, false)
end

return function(spec: SpecTypes.Spec)
    spec.test("a stored entry reads back as a delivery, its ends and number from its place", function(expect)
        local delivery = incoming(stored(), 3)
        expect.truthy(delivery ~= nil, "read")
        if delivery ~= nil then
            expect.equal(delivery.seq, 3)
            expect.equal(delivery.from, SOURCE)
            expect.equal(delivery.to, TARGET)
            expect.equal(delivery.amounts, { coins = 50 })
            expect.equal(delivery.args, { amount = 50 })
            expect.equal(delivery.uniques, nil, "no unique item")
        end
        local outgoing = readDelivery(stored(), `{TARGET}#4`, SOURCE, true)
        expect.equal(outgoing and outgoing.from, SOURCE, "an outbox entry comes from its record")
        expect.equal(outgoing and outgoing.to, TARGET)
    end)

    spec.test("the stored form leaves out what the key and the zone say, and empty amounts", function(expect)
        local delivery = incoming(stored(), 7)
        assert(delivery ~= nil, "read")
        expect.equal(
            storedDelivery(delivery),
            { operation = "Coins.receiveGift", args = { amount = 50 }, amounts = { coins = 50 } }
        )
        local letter = incoming({ operation = "Mail.receive" }, 8)
        assert(letter ~= nil, "a message moves nothing")
        expect.equal(letter.amounts, {})
        expect.equal(storedDelivery(letter), { operation = "Mail.receive" })
    end)

    spec.test("unique item ids come back sorted, and an empty list as none", function(expect)
        local carrying = stored()
        carrying.uniques = { "sword-b", "sword-a" }
        local delivery = incoming(carrying, 1)
        expect.equal(delivery and delivery.uniques, { "sword-a", "sword-b" })
        carrying.uniques = {}
        local empty = incoming(carrying, 1)
        expect.truthy(empty ~= nil and empty.uniques == nil, "empty list")
    end)

    spec.test(
        "the number an entry follows reads back, and one that does not come before it is refused",
        function(expect)
            local first = stored()
            first.after = 0
            local delivery = incoming(first, 1800000000246)
            expect.equal(delivery and delivery.after, 0, "the first of its pair follows nothing")
            local next = stored()
            next.after = 1800000000246
            local second = incoming(next, 1800000000247)
            expect.equal(second and second.after, 1800000000246)
            local forgotten = incoming(stored(), 4)
            expect.truthy(forgotten ~= nil and forgotten.after == nil, "a pair its source forgot")
            next.after = 1800000000247
            expect.equal(incoming(next, 1800000000247), nil, "follows itself")
            next.after = 2.5
            expect.equal(incoming(next, 1800000000247), nil, "a whole number")
            next.after = "1"
            expect.equal(incoming(next, 1800000000247), nil)
        end
    )

    spec.test("what is not a delivery is refused, whatever wrote it", function(expect)
        expect.equal(incoming(nil, 1), nil)
        expect.equal(incoming("gift", 1), nil)
        expect.equal(incoming(stored(), 0), nil, "sequence numbers start at 1")
        expect.equal(incoming(stored(), 1.5), nil, "a sequence number is whole")
        expect.equal(readDelivery(stored(), "player/u1", TARGET, false), nil, "a key without a number")
        expect.equal(readDelivery(stored(), 7, TARGET, false), nil, "a key that is no text")
        local noOperation = stored()
        noOperation.operation = nil
        expect.equal(incoming(noOperation, 1), nil)
        local badAmount = stored()
        badAmount.amounts = { coins = "fifty" }
        expect.equal(incoming(badAmount, 1), nil)
        local badUnique = stored()
        badUnique.uniques = { 12 }
        expect.equal(incoming(badUnique, 1), nil)
    end)

    spec.test("a zone gives its deliveries by key and leaves the rest out", function(expect)
        local zone: { [unknown]: unknown } = { [`{SOURCE}#1`] = stored(), junk = stored(), [7] = stored() }
        local deliveries = readDeliveries(zone, TARGET, false)
        expect.truthy(deliveries[`{SOURCE}#1`] ~= nil, "the delivery")
        expect.equal(deliveries.junk, nil)
        local count = 0
        for _ in deliveries do
            count += 1
        end
        expect.equal(count, 1)
        expect.equal(readDeliveries(nil, TARGET, false), {})
        expect.equal(readDeliveries("outbox", TARGET, true), {})
    end)

    spec.test("counters keep the numbers by partner and give a table of their own", function(expect)
        local zone = { ["player/u1"] = 3, ["player/u2"] = "4", [5] = 6 }
        local counters = readCounters(zone)
        expect.equal(counters, { ["player/u1"] = 3 })
        counters["player/u1"] = 9
        expect.equal(zone["player/u1"], 3, "the zone is not changed")
        expect.equal(readCounters(nil), {})
    end)

    spec.test("the key of an entry is its partner and its sequence number, and splits back", function(expect)
        expect.equal(entryKey(TARGET, 3), "player/u2345678901#3")
        expect.equal(entryKey("world/wchest", 12), "world/wchest#12")
        local partner, seq = splitKey("player/u2345678901#1800000000246")
        expect.equal(partner, TARGET)
        expect.equal(seq, 1800000000246)
        local named, last = splitKey("world/a#b#12")
        expect.equal(named, "world/a#b", "the number is after the last separator")
        expect.equal(last, 12)
        expect.equal({ splitKey("player/u1#0") }, {})
        expect.equal({ splitKey("#12") }, {})
    end)

    spec.test("entries are handled by partner, then in sequence", function(expect)
        local function entry(to: string, seq: number)
            local delivery = readDelivery(stored(), `{to}#{seq}`, SOURCE, true)
            assert(delivery ~= nil, "no delivery")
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
