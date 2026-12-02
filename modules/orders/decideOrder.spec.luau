local OrdersTypes = require("./OrdersTypes")
local RecordTypes = require("../../src/core/record/RecordTypes")
local SpecTypes = require("../../bench/spec/SpecTypes")
local asTable = require("../../src/libraries/asTable")
local decideOrder = require("./decideOrder")
local writeRecord = require("../../src/core/record/writeRecord")

local WRITTEN: RecordTypes.Written = { build = "1", server = "job", place = 1234567890, at = 0 }
local LIMITS: OrdersTypes.Limits = { maxPending = 3, maxPerSender = 2, maxBytes = 2000 }

local function order(by: string): OrdersTypes.SupportOrder
    return { kind = "apply", by = by, operation = "Coins.mint", args = 5, seq = 1 }
end

local function held(zones: { [string]: unknown }): unknown
    return writeRecord({
        format = 2,
        data = { coins = { balance = 9 } },
        meta = {
            owner = { sessionId = "job#1", epoch = 4, renewCount = 17 },
            lastSession = { session = "job#1", revision = 17 },
            written = WRITTEN,
        },
        zones = zones,
    })
end

return function(spec: SpecTypes.Spec)
    spec.test("adds the order and changes nothing the owner writes", function(expect)
        local decision, record =
            decideOrder(held({ clock = { sessions = 4 } }), "t1", order("support"), LIMITS, WRITTEN)
        expect.equal(decision, "Added")
        assert(record ~= nil, "no record")
        expect.equal(record.meta.owner, { sessionId = "job#1", epoch = 4, renewCount = 17 }, "not a sign of life")
        expect.equal(record.data, { coins = { balance = 9 } })
        expect.equal(record.zones.clock, { sessions = 4 }, "other zones carried")
        expect.equal(record.zones.orders, { t1 = order("support") })
    end)

    spec.test("numbers each order after the highest in the zone", function(expect)
        local zone = { a = order("x"), b = { kind = "lift", by = "y", seq = 4 } }
        local _, record = decideOrder(held({ orders = zone }), "c", order("support"), LIMITS, WRITTEN)
        assert(record ~= nil, "no record")
        local orders: { [unknown]: unknown } = asTable(record.zones.orders) or {}
        local added: { [unknown]: unknown } = asTable(orders.c) or {}
        expect.equal(added.seq, 5)
    end)

    spec.test("refuses a duplicate, a full zone, a value that is not a record", function(expect)
        local zone = { t1 = order("support") }
        expect.equal((decideOrder(held({ orders = zone }), "t1", order("support"), LIMITS, WRITTEN)), "AlreadyThere")
        expect.equal(
            (decideOrder(held({ ordersDone = { t1 = 3 } }), "t1", order("support"), LIMITS, WRITTEN)),
            "AlreadyDone"
        )
        local two = { a = order("events"), b = order("events") }
        expect.equal((decideOrder(held({ orders = two }), "c", order("events"), LIMITS, WRITTEN)), "Full")
        expect.equal((decideOrder(held({ orders = two }), "c", order("support"), LIMITS, WRITTEN)), "Added")
        local three = { a = order("x"), b = order("y"), c = order("z") }
        expect.equal((decideOrder(held({ orders = three }), "d", order("support"), LIMITS, WRITTEN)), "Full")
        expect.equal((decideOrder({ format = 2 }, "t1", order("support"), LIMITS, WRITTEN)), "Corrupt")
        expect.equal((decideOrder("text", "t1", order("support"), LIMITS, WRITTEN)), "Corrupt")
    end)

    spec.test("an absent key becomes a record nobody holds, with the order", function(expect)
        local decision, record = decideOrder(nil, "t1", order("support"), LIMITS, WRITTEN)
        expect.equal(decision, "Added")
        assert(record ~= nil, "no record")
        expect.equal(record.meta.owner, { epoch = 0, renewCount = 0 })
        expect.equal(record.zones.orders, { t1 = order("support") })
    end)
end
