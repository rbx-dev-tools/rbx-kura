-- The fold of requirement A20 (design 29.5): the stamp of an owner write enters `meta.clock` at the
-- next write, whoever makes it, and every transform of the library on a record starts with it.
local InboxTypes = require("../../../modules/inbox/InboxTypes")
local OrdersTypes = require("../../../modules/orders/OrdersTypes")
local RecordTypes = require("./RecordTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local asTable = require("../../libraries/asTable")
local depositTransform = require("../../../modules/inbox/depositTransform")
local foldClock = require("./foldClock")
local fs = require("@lune/fs")
local limitsOf = require("../../../modules/inbox/limitsOf")
local listSources = require("../../../bench/libraries/listSources")
local orderTransform = require("../../../modules/orders/orderTransform")
local readRecord = require("./readRecord")
local writeRecord = require("./writeRecord")

local STAMP: RecordTypes.Written = { owner = false }

-- Every file under `src` and `tools` that calls `UpdateAsync`, and where the transform it sends
-- folds: the file that holds the transform, or `false` with the reason the key is not a record. A
-- new call fails the last test until it is listed here, so a new transform cannot forget the fold.
-- The order tool over Open Cloud has no `UpdateAsync`: it runs `orderTransform`, which folds.
local CALLS: { [string]: string | false } = {
    ["src/core/tools/fenceRecord.luau"] = "src/core/tools/fenceRecord.luau",
    ["src/core/tools/repairCorruptRecord.luau"] = "src/core/tools/repairCorruptRecord.luau",
    ["src/core/services/createRobloxServices.luau"] = false, -- the port: sends the caller's transform
    ["src/core/services/createStoragePort.luau"] = false, -- the port: sends the caller's transform
    ["src/core/services/createReadOnlyStores.luau"] = false, -- the read-only port: sends the caller's transform
    ["src/core/store/countWrites.luau"] = false, -- the port of the modules: counts, sends the transform
    ["modules/inbox/countSweepWrites.luau"] = false, -- the port of the sweep: counts, sends the transform
    ["src/core/session/acquireRecord.luau"] = "src/core/session/acquireRecord.luau",
    ["src/core/session/quarantineRecord.luau"] = false, -- the quarantine copy, written once
    ["src/core/session/sendSave.luau"] = "src/core/session/sendSave.luau",
    ["modules/inbox/deposit.luau"] = "modules/inbox/depositTransform.luau",
    ["modules/orders/placeOrder.luau"] = "modules/orders/orderTransform.luau",
    ["bench/modules/createReceiptBench.luau"] = false, -- a port of the bench: passes it on
    ["modules/shared/eraseShared.luau"] = false, -- a shared key (design 34.3), not a record
    ["modules/shared/pumpQueue.luau"] = false, -- a shared key (design 34.3), not a record
    ["modules/transactions/createDecisionStore.luau"] = false, -- a decision key, not a record
    ["src/testing/interceptCalls.luau"] = false, -- a port of the specs: passes it on
}

local function keyInfo(updatedMs: number): ServiceTypes.KeyInfo
    return {
        Version = "v1",
        CreatedTime = 1700000000000,
        UpdatedTime = updatedMs,
        GetUserIds = function(_: ServiceTypes.KeyInfo): { number }
            return { 1234567890 }
        end,
        GetMetadata = function(_: ServiceTypes.KeyInfo): { [string]: unknown }
            return {}
        end,
    }
end

-- A record of epoch 4 that nobody holds, last written by an owner or not.
local function stored(owner: boolean?, clock: unknown?): { [string]: unknown }
    local written = table.clone(STAMP)
    written.owner = owner == true
    return writeRecord({
        format = 2,
        data = { coins = { balance = 9 } },
        meta = { owner = { epoch = 4, renewCount = 17 }, written = written },
        zones = if clock ~= nil then { clock = clock } else {},
    })
end

local function clockOf(value: unknown): { [unknown]: unknown }?
    local fields = asTable(value)
    local meta = if fields ~= nil then asTable(fields.meta) else nil
    return if meta ~= nil then asTable(meta.clock) else nil
end

local function count(source: string, pattern: string): number
    local _, found = string.gsub(source, pattern, "")
    return found
end

return function(spec: SpecTypes.Spec)
    spec.test("an owner write is folded: its stamp, and the count kept", function(expect)
        local value = stored(true, { sessions = 6, holder = { session = "job-a#1", place = 1, since = 2 } })
        local folded = foldClock(value, keyInfo(1800000123500))
        expect.equal(clockOf(folded), {
            sessions = 6,
            holder = { session = "job-a#1", place = 1, since = 2 },
            ownerWrite = 1800000123.5,
        })
        expect.equal(
            clockOf(value),
            { sessions = 6, holder = { session = "job-a#1", place = 1, since = 2 } },
            "not in place"
        )
        local record = readRecord(folded)
        expect.truthy(record ~= nil, "still a record")
    end)

    spec.test("a write that is not an owner's is carried, and so is a value with no stamp", function(expect)
        local carried = { sessions = 6, ownerWrite = 1700000000 }
        local other = stored(false, carried)
        expect.equal(foldClock(other, keyInfo(1800000123000)), other, "the same value")
        local older = stored(nil, carried)
        expect.equal(foldClock(older, keyInfo(1800000123000)), older, "a stamp of an older build")
        local owned = stored(true, carried)
        expect.equal(foldClock(owned, nil), owned, "no key info: nothing to fold")
        expect.equal(foldClock(owned, keyInfo(0)), owned, "a stamp of 0, a tool's that read no time")
        expect.equal(foldClock(nil, keyInfo(1)), nil)
        expect.equal(foldClock("text", keyInfo(1)), "text")
    end)

    spec.test("a zone with no count starts from the epoch", function(expect)
        expect.equal(clockOf(foldClock(stored(true, nil), keyInfo(5000))), { sessions = 4, ownerWrite = 5 })
    end)

    spec.test("the deposit and the order fold before they decide, and are no owner writes", function(expect)
        local entry: InboxTypes.Delivery = {
            from = "player/u1001",
            to = "player/u1234567890",
            seq = 1,
            operation = "Coins.receiveGift",
            args = { id = "g1", amount = 5 },
            amounts = { coins = 5 },
        }
        local limits: InboxTypes.Limits = limitsOf({ inboxMaxEntries = 3, inboxMaxPerSender = 2 })
        local order: OrdersTypes.SupportOrder = { kind = "apply", by = "support", operation = "Coins.mint", seq = 1 }
        local orderLimits: OrdersTypes.Limits = { maxPending = 3, maxPerSender = 2, maxBytes = 2000 }
        local transforms: { ServiceTypes.Transform } = {
            depositTransform(entry, limits, 1800000000, {}),
            orderTransform("t1", order, orderLimits, STAMP, {}),
        }
        for _, transform in transforms do
            local written = transform(stored(true, { sessions = 6 }), keyInfo(1800000060000))
            expect.equal(clockOf(written), { sessions = 6, ownerWrite = 1800000060 })
            local record = readRecord(written)
            expect.truthy(
                record ~= nil and record.meta.written ~= nil and record.meta.written.owner ~= true,
                "no owner write"
            )
        end
    end)

    spec.test(
        "every call of UpdateAsync of the library and its tools folds, or is listed as no record",
        function(expect)
            local paths = listSources("src")
            for _, path in listSources("tools") do
                table.insert(paths, path)
            end
            for _, path in paths do
                local calls = count(fs.readFile(path), ":UpdateAsync%(")
                if calls > 0 then
                    local folds = CALLS[path]
                    expect.truthy(folds ~= nil, `{path} calls UpdateAsync: list it in foldClock.spec, and fold`)
                    if type(folds) == "string" then
                        expect.truthy(count(fs.readFile(folds), "foldClock%(") >= calls, `{folds} does not fold`)
                    end
                end
            end
            for path in CALLS do
                expect.truthy(fs.isFile(path), `{path} is listed and gone`)
            end
        end
    )
end
