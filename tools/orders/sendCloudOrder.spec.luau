-- The order tool over Open Cloud (design 33.1) against a fake of the entries API: the order lands
-- in `meta.orders` as `placeOrder` writes it in a server, the write is conditional and retried on
-- a conflict, and every refusal of the transform is the server's, with nothing written.
local CloudOrderTypes = require("./CloudOrderTypes")
local CloudTypes = require("../../bench/cloud/CloudTypes")
local KuraTypes = require("../../src/KuraTypes")
local OrdersFormat = require("../../modules/orders/OrdersFormat")
local OrdersTypes = require("../../modules/orders/OrdersTypes")
local RecordFormat = require("../../src/core/record/RecordFormat")
local SpecTypes = require("../../bench/spec/SpecTypes")
local asTable = require("../../src/libraries/asTable")
local cloudStamp = require("./cloudStamp")
local createFakeCloud = require("./createFakeCloud")
local createMemoryWorld = require("../../src/testing/createMemoryWorld")
local decodeJson = require("../../bench/cloud/decodeJson")
local placeCloudOrderAsync = require("./placeCloudOrder")
local placeOrder = require("../../modules/orders/placeOrder")
local refundCloudOrderAsync = require("./refundCloudOrder")
local serde = require("@lune/serde")

local API_KEY = "test-key-0000-not-a-real-key"
local STORE = "mygame.players"
local KEY = "u1234567890"
local LIMITS: OrdersTypes.Limits = {
    maxPending = OrdersFormat.ORDERS_MAX_PENDING,
    maxPerSender = OrdersFormat.ORDERS_MAX_PER_SENDER,
    maxBytes = OrdersFormat.ORDER_MAX_BYTES,
}

local function give(amount: number, by: string): OrdersTypes.OrderRequest
    return { kind = "apply", by = by, operation = "Coins.mint", args = amount, note = "ticket" }
end

-- A record a server holds: an owner, data, one order pending and one done.
local function heldRecord(): { [string]: unknown }
    return {
        format = RecordFormat.FORMAT,
        data = { coins = { balance = 5 } },
        meta = {
            owner = { sessionId = "job-a/1", epoch = 3, renewCount = 7 },
            orders = { ["ticket-1"] = { kind = "apply", by = "support", operation = "Coins.mint", args = 1, seq = 1 } },
            ordersDone = { ["ticket-0"] = 1 },
        },
    }
end

-- The field at the end of a path of names, or nil where the path stops.
local function dig(value: unknown, ...: string): unknown
    local current = value
    for _, name in { ... } do
        local fields = asTable(current)
        if fields == nil then
            return nil
        end
        current = fields[name]
    end
    return current
end

local function call(cloud: CloudOrderTypes.FakeCloud): CloudOrderTypes.CloudCall
    return {
        transport = cloud.transport,
        apiKey = API_KEY,
        target = { universeId = "1234567890", store = STORE, key = KEY },
        written = cloudStamp(1_800_000_000),
    }
end

-- A stored value through JSON, without `meta.written`, the one field the two writers stamp apart.
local function comparable(value: unknown): unknown
    local copy = decodeJson(serde.encode("json", { value = value }))
    local fields = asTable(copy and copy.value)
    local meta = asTable(fields and fields.meta)
    if meta ~= nil then
        meta.written = nil
    end
    return fields
end

-- What `placeOrder` leaves in the key of a memory world that held `stored`.
local function inGame(stored: unknown, orderId: string, order: OrdersTypes.SupportOrder): unknown
    local world = createMemoryWorld()
    if stored ~= nil then
        world.put(STORE, KEY, stored)
    end
    local result = placeOrder(world.server("A"), { store = STORE, key = KEY }, orderId, order, LIMITS)
    assert(result.ok, "the in-game placement failed")
    return world.stored(STORE, KEY)
end

local function supportOrder(request: OrdersTypes.OrderRequest): OrdersTypes.SupportOrder
    return {
        kind = request.kind,
        by = request.by,
        operation = request.operation,
        args = request.args,
        note = request.note,
        seq = 1,
    }
end

local function writes(cloud: CloudOrderTypes.FakeCloud): number
    local count = 0
    for _, request in cloud.requests do
        if request.method ~= "GET" then
            count += 1
        end
    end
    return count
end

return function(spec: SpecTypes.Spec)
    spec.test("the order lands as placeOrder writes it, with the user ids and attributes kept", function(expect)
        local cloud = createFakeCloud(API_KEY)
        local attributes: { [string]: unknown } = { source = "game" }
        cloud.put(KEY, heldRecord(), { "users/1234567890" }, attributes)
        local result = placeCloudOrderAsync(call(cloud), give(100, "support"), "ticket-2")
        expect.equal(result, { ok = true, value = nil })
        local entry = cloud.entries[KEY]
        local expected = inGame(heldRecord(), "ticket-2", supportOrder(give(100, "support")))
        expect.equal(comparable(entry.value), comparable(expected), "the same record as the server's")
        expect.equal(dig(comparable(expected), "meta", "orders", "ticket-2", "seq"), 2, "the server placed it")
        expect.equal(dig(entry.value, "meta", "orders", "ticket-2", "seq"), 2, "after the pending one")
        expect.equal(dig(entry.value, "meta", "owner", "renewCount"), 7, "never a sign of life")
        expect.equal(entry.users, { "users/1234567890" }, "user ids kept")
        expect.equal(entry.attributes, { source = "game" }, "attributes kept")
        local written = dig(entry.value, "meta", "written")
        expect.equal(
            written,
            { build = "order-tool", server = "open-cloud", place = 0, at = 1_800_000_000, owner = false }
        )
        local patch = decodeJson(cloud.requests[2].body or "")
        expect.equal(cloud.requests[2].method, "PATCH")
        expect.equal(patch and patch.etag, "etag-1", "conditioned on the version read")
    end)

    spec.test("an order on a record an owner wrote last folds the stamp of that write (A20)", function(expect)
        local cloud = createFakeCloud(API_KEY)
        local released = heldRecord()
        local meta: { [unknown]: unknown } = asTable(released.meta) or {}
        meta.owner = { epoch = 3, renewCount = 8 }
        meta.written = { build = "1", server = "job-a", place = 1234567890, at = 1_800_000_000, owner = true }
        cloud.put(KEY, released, { "users/1234567890" }, nil)
        expect.equal(placeCloudOrderAsync(call(cloud), give(5, "support"), "ticket-3"), { ok = true, value = nil })
        local clock = dig(cloud.entries[KEY].value, "meta", RecordFormat.CLOCK_ZONE)
        -- The entry was revision 1 of the fake, stamped one second after its made-up date.
        expect.equal(clock, { sessions = 3, ownerWrite = 1_800_000_001 })
        expect.equal(dig(cloud.entries[KEY].value, "meta", "written", "owner"), false)
    end)

    spec.test("an absent record is created as a server creates it, and only if still absent", function(expect)
        local cloud = createFakeCloud(API_KEY)
        expect.equal(placeCloudOrderAsync(call(cloud), give(5, "events"), "event-1"), { ok = true, value = nil })
        expect.equal(cloud.requests[2].method, "POST")
        local expected = inGame(nil, "event-1", supportOrder(give(5, "events")))
        expect.equal(comparable(cloud.entries[KEY].value), comparable(expected))
        expect.equal(cloud.entries[KEY].users, {}, "no user id, as a server's placement")
    end)

    spec.test("a write that lost a race is retried on a fresh read", function(expect)
        local cloud = createFakeCloud(API_KEY)
        cloud.put(KEY, heldRecord(), { "users/1234567890" }, nil)
        local raced = false
        cloud.beforeWrite = function(key: string)
            if not raced then
                raced = true
                -- A server saves the record between the tool's read and its write.
                local saved = heldRecord()
                saved.meta = {
                    owner = { sessionId = "job-a/1", epoch = 3, renewCount = 8 },
                    ordersDone = { ["ticket-0"] = 1, ["ticket-1"] = 2 },
                }
                cloud.put(key, saved, { "users/1234567890" }, nil)
            end
        end
        expect.equal(placeCloudOrderAsync(call(cloud), give(100, "support"), "ticket-2"), { ok = true, value = nil })
        expect.equal(writes(cloud), 2, "one refused, one written")
        expect.equal(
            dig(cloud.entries[KEY].value, "meta", "orders", "ticket-2", "seq"),
            1,
            "placed on the saved record"
        )
        expect.equal(
            dig(cloud.entries[KEY].value, "meta", "orders", "ticket-1"),
            nil,
            "the order the server applied stays gone"
        )
    end)

    spec.test("an entry that changes under every write gives up after a bound", function(expect)
        local cloud = createFakeCloud(API_KEY)
        cloud.put(KEY, heldRecord(), {}, nil)
        cloud.beforeWrite = function(key: string)
            cloud.put(key, heldRecord(), {}, nil)
        end
        local result = placeCloudOrderAsync(call(cloud), give(1, "support"), "ticket-2")
        expect.equal(result.ok, false)
        expect.equal(if result.ok then nil else result.reason, "SaveFailed")
        expect.equal(writes(cloud), 5)
    end)

    spec.test("a duplicate is refused, pending or done, with nothing written", function(expect)
        local cloud = createFakeCloud(API_KEY)
        cloud.put(KEY, heldRecord(), {}, nil)
        local pending = placeCloudOrderAsync(call(cloud), give(1, "support"), "ticket-1")
        expect.equal(pending, { ok = false, reason = "Duplicate", detail = "AlreadyThere" })
        local done = placeCloudOrderAsync(call(cloud), give(1, "support"), "ticket-0")
        expect.equal(done, { ok = false, reason = "Duplicate", detail = "AlreadyDone" })
        expect.equal(placeCloudOrderAsync(call(cloud), give(1, "support"), "ticket-2"), { ok = true, value = nil })
        local again = placeCloudOrderAsync(call(cloud), give(1, "support"), "ticket-2")
        expect.equal(again, { ok = false, reason = "Duplicate", detail = "AlreadyThere" }, "a retry counts as placed")
        expect.equal(writes(cloud), 1)
    end)

    spec.test("a refund is one order per purchase", function(expect)
        local cloud = createFakeCloud(API_KEY)
        cloud.put(KEY, heldRecord(), {}, nil)
        local refund: OrdersTypes.Refund = { purchase = "p-77", operation = "Shop.takeBack", by = "refunds" }
        expect.equal(refundCloudOrderAsync(call(cloud), refund), { ok = true, value = nil })
        expect.equal(refundCloudOrderAsync(call(cloud), refund).ok, false, "delivered twice")
        expect.equal(dig(cloud.entries[KEY].value, "meta", "orders", "refund/p-77", "purchase"), "p-77")
    end)

    spec.test("the quotas and the checks of a server hold", function(expect)
        local cloud = createFakeCloud(API_KEY)
        local limited = call(cloud)
        limited.limits = { maxPending = 100, maxPerSender = 1, maxBytes = 2000 }
        cloud.put(KEY, heldRecord(), {}, nil)
        local full = placeCloudOrderAsync(limited, give(1, "support"), "ticket-2")
        expect.equal(if full.ok then nil else full.reason, "TooMany")
        local empty = placeCloudOrderAsync(call(cloud), { kind = "apply", by = "support" }, "x")
        expect.equal(if empty.ok then nil else empty.reason, "Invalid")
        local huge = placeCloudOrderAsync(call(cloud), give(1, string.rep("x", 3000)), "x")
        expect.equal(if huge.ok then nil else huge.reason, "TooLarge")
        expect.equal(writes(cloud), 0)
    end)

    spec.test("a record that cannot be read or is erased is never written over", function(expect)
        local cloud = createFakeCloud(API_KEY)
        local cases: { { value: unknown, reason: KuraTypes.Reason } } = {
            { value = "not a record", reason = "Corrupt" },
            { value = { format = RecordFormat.FORMAT, data = {} }, reason = "Corrupt" },
            { value = { format = RecordFormat.FORMAT + 1, data = {}, meta = {} }, reason = "NewerData" },
            {
                value = {
                    format = RecordFormat.FORMAT,
                    data = {},
                    meta = { owner = { epoch = 4, renewCount = 0 }, erased = 1 },
                },
                reason = "Erased",
            },
        }
        for _, case in cases do
            cloud.put(KEY, case.value, {}, nil)
            local before = cloud.entries[KEY]
            local result = placeCloudOrderAsync(call(cloud), give(1, "support"), "ticket-2")
            expect.equal(if result.ok then nil else result.reason, case.reason)
            expect.equal(cloud.entries[KEY], before, "untouched")
        end
        expect.equal(writes(cloud), 0)
    end)

    spec.test("a write refused against an unchanged entry stops at once", function(expect)
        local cloud = createFakeCloud(API_KEY)
        cloud.put(KEY, heldRecord(), {}, nil)
        cloud.intercept = function(request: CloudTypes.Request): CloudTypes.Response?
            if request.method == "PATCH" then
                return { ok = false, statusCode = 400, body = '{"code":"INVALID_ARGUMENT"}' }
            end
            return nil
        end
        local result = placeCloudOrderAsync(call(cloud), give(1, "support"), "ticket-2")
        expect.equal(if result.ok then nil else result.reason, "SaveFailed")
        expect.equal(writes(cloud), 1)
    end)

    spec.test("the API key is in no answer, even when the service repeats it", function(expect)
        local cloud = createFakeCloud(API_KEY)
        cloud.put(KEY, heldRecord(), {}, nil)
        local echo = serde.encode("json", { message = `key {API_KEY} refused` })
        for _, status in { 403, 500 } do
            for _, method in { "GET", "PATCH" } do
                cloud.intercept = function(request: CloudTypes.Request): CloudTypes.Response?
                    if request.method == method then
                        return { ok = false, statusCode = status, body = echo }
                    end
                    return nil
                end
                local result = placeCloudOrderAsync(call(cloud), give(1, "support"), `t-{status}-{method}`)
                local detail = if result.ok then "" else tostring(result.detail)
                expect.equal(result.ok, false)
                expect.equal(string.find(detail, API_KEY, 1, true), nil, `{status} on {method}`)
                expect.truthy(string.find(detail, tostring(status), 1, true), "the status is told")
            end
        end
        cloud.intercept = nil
        local wrong = call(cloud)
        wrong.apiKey = "another-key-also-not-real"
        local refused = placeCloudOrderAsync(wrong, give(1, "support"), "t-401")
        expect.equal(if refused.ok then nil else refused.reason, "SaveFailed")
    end)
end
