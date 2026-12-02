local InboxTypes = require("./InboxTypes")
local RecordTypes = require("../../src/core/record/RecordTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local SpecTypes = require("../../bench/spec/SpecTypes")
local decideDeposit = require("./decideDeposit")
local depositTransform = require("./depositTransform")
local limitsOf = require("./limitsOf")
local readRecord = require("../../src/core/record/readRecord")
local storedDelivery = require("./storedDelivery")

local SOURCE, TARGET = "player/u1234567890", "player/u2345678901"
local LIMITS: InboxTypes.Limits = limitsOf({ inboxMaxEntries = 4, inboxMaxPerSender = 2 })
local WRITTEN: RecordTypes.Written = { build = "318", server = "job", place = 1234567890, at = 1796054400 }

local function entry(seq: number, from: string?): InboxTypes.Delivery
    return {
        from = from or SOURCE,
        to = TARGET,
        seq = seq,
        operation = "Coins.receiveGift",
        args = { amount = 5 },
        amounts = { coins = 5 },
    }
end

-- A stored record held by a session, with the given zones.
local function stored(zones: { [string]: unknown }): { [string]: unknown }
    local meta: { [string]: unknown } = {
        owner = { sessionId = "job#1", epoch = 4, renewCount = 7 },
        lastSession = { session = "job#1", revision = 7 },
    }
    for name, zone in zones do
        meta[name] = zone
    end
    return { format = 2, data = { coins = { balance = 10 } }, meta = meta }
end

return function(spec: SpecTypes.Spec)
    spec.test("an absent key gets a record with no owner and the entry", function(expect)
        local decision, record = decideDeposit(nil, entry(1), LIMITS, WRITTEN)
        expect.equal(decision, "Added")
        assert(record ~= nil, "no record")
        expect.equal(record.meta.owner, { epoch = 0, renewCount = 0 })
        expect.equal(record.data, {})
        expect.equal(record.zones.inbox, { [SOURCE .. "#1"] = storedDelivery(entry(1)) }, "stored without its ends")
    end)

    spec.test("the entry joins the inbox and nothing else moves", function(expect)
        local before = stored({
            inbox = { ["player/u3456789012#2"] = storedDelivery(entry(2, "player/u3456789012")) },
            sent = { x = 1 },
        })
        local decision, record = decideDeposit(before, entry(1), LIMITS, WRITTEN)
        expect.equal(decision, "Added")
        assert(record ~= nil, "no record")
        expect.equal(record.meta.owner, { sessionId = "job#1", epoch = 4, renewCount = 7 }, "not a sign of life")
        expect.equal(record.meta.lastSession, { session = "job#1", revision = 7 })
        expect.equal(record.data, { coins = { balance = 10 } })
        expect.equal(record.zones.sent, { x = 1 })
        expect.equal(record.meta.written, WRITTEN)
        local inbox = record.zones.inbox
        expect.equal(inbox, {
            ["player/u3456789012#2"] = storedDelivery(entry(2, "player/u3456789012")),
            [SOURCE .. "#1"] = storedDelivery(entry(1)),
        })
    end)

    spec.test("an entry at or below applied is already applied", function(expect)
        local before = stored({ applied = { [SOURCE] = 3 } })
        expect.equal((decideDeposit(before, entry(3), LIMITS, WRITTEN)), "AlreadyApplied")
        expect.equal((decideDeposit(before, entry(1), LIMITS, WRITTEN)), "AlreadyApplied")
        expect.equal((decideDeposit(before, entry(4), LIMITS, WRITTEN)), "Added")
    end)

    spec.test("an entry that is in the inbox is already there", function(expect)
        local before = stored({ inbox = { [SOURCE .. "#1"] = entry(1) } })
        local decision, record = decideDeposit(before, entry(1), LIMITS, WRITTEN)
        expect.equal(decision, "AlreadyThere")
        expect.equal(record, nil)
    end)

    spec.test("the quota of one sender and the quota of the inbox refuse", function(expect)
        local twoOfOne = stored({ inbox = { [SOURCE .. "#1"] = entry(1), [SOURCE .. "#2"] = entry(2) } })
        expect.equal((decideDeposit(twoOfOne, entry(3), LIMITS, WRITTEN)), "InboxFull")
        expect.equal((decideDeposit(twoOfOne, entry(1, "player/u9"), LIMITS, WRITTEN)), "Added", "another sender")
        local full: { [string]: unknown } = {}
        for index = 1, 4 do
            full[`player/u{index}#1`] = entry(1, `player/u{index}`)
        end
        expect.equal((decideDeposit(stored({ inbox = full }), entry(1), LIMITS, WRITTEN)), "InboxFull")
    end)

    spec.test("a forgotten source at or below the floor is too old, above it is taken", function(expect)
        local now = WRITTEN.at * 1000
        local before = stored({ appliedFloor = now - 5000, applied = { ["player/u9"] = now - 1000 } })
        expect.equal((decideDeposit(before, entry(now - 5000), LIMITS, WRITTEN)), "TooOld", "it may be applied")
        expect.equal((decideDeposit(before, entry(now - 9000), LIMITS, WRITTEN)), "TooOld")
        expect.equal((decideDeposit(before, entry(now - 4999), LIMITS, WRITTEN)), "Added", "sent after it")
        local remembered = stored({ appliedFloor = now - 5000, applied = { [SOURCE] = now - 9000 } })
        local decision = decideDeposit(remembered, entry(now - 8000), LIMITS, WRITTEN)
        expect.equal(decision, "Added", "a source it remembers is judged by its own number")
        local waiting = stored({ appliedFloor = now - 5000, inbox = { [`{SOURCE}#{now - 6000}`] = entry(1) } })
        local again = decideDeposit(waiting, entry(now - 6000), LIMITS, WRITTEN)
        expect.equal(again, "AlreadyThere", "an entry deposited before the floor rose is still found")
    end)

    spec.test("a new source past appliedMaxPartners recent ones waits, an old one does not count", function(expect)
        local now = WRITTEN.at * 1000
        local limits = limitsOf({ appliedMaxPartners = 2, appliedKeepSeconds = 60 })
        local full = stored({ applied = { ["player/u1"] = now - 1000, ["player/u2"] = now - 2000 } })
        expect.equal((decideDeposit(full, entry(now), limits, WRITTEN)), "InboxFull")
        expect.equal((decideDeposit(full, entry(now, "player/u1"), limits, WRITTEN)), "Added", "a known one")
        local aged = stored({ applied = { ["player/u1"] = now - 1000, ["player/u2"] = now - 61000 } })
        expect.equal((decideDeposit(aged, entry(now), limits, WRITTEN)), "Added", "one is old: it will be forgotten")
        local queued = stored({
            applied = { ["player/u1"] = now - 1000 },
            inbox = { [`player/u3#{now - 500}`] = entry(1) },
        })
        expect.equal((decideDeposit(queued, entry(now), limits, WRITTEN)), "InboxFull", "the inbox counts too")
    end)

    spec.test("an erased record and a value that is not a record take nothing", function(expect)
        -- The erasure marker is a field of `meta` like a zone is, for whoever builds the value.
        local erased = stored({ erased = 1796054400 })
        expect.equal((decideDeposit(erased, entry(1), LIMITS, WRITTEN)), "Erased")
        expect.equal((decideDeposit("not a record", entry(1), LIMITS, WRITTEN)), "Corrupt")
        expect.equal((decideDeposit({ format = 2, data = {}, meta = {} }, entry(1), LIMITS, WRITTEN)), "Corrupt")
    end)

    spec.test("the transform writes the record, keeps the key info and records its decision", function(expect)
        local seen: InboxTypes.DepositSeen = {}
        local transform = depositTransform(entry(1), LIMITS, WRITTEN, seen)
        local info: ServiceTypes.KeyInfo = {
            Version = "v",
            CreatedTime = 0,
            UpdatedTime = 0,
            GetUserIds = function(_: ServiceTypes.KeyInfo): { number }
                return { 2345678901 }
            end,
            GetMetadata = function(_: ServiceTypes.KeyInfo): { [string]: unknown }
                return { tag = "kept" }
            end,
        }
        local value, userIds, metadata = transform(stored({}), info)
        expect.equal(seen.decision, "Added")
        expect.equal(userIds, { 2345678901 })
        expect.equal(metadata, { tag = "kept" })
        local record = readRecord(value)
        expect.truthy(record ~= nil and record.zones.inbox ~= nil, "a record with an inbox")

        local cancelled = transform(stored({ applied = { [SOURCE] = 1 } }), info)
        expect.equal(cancelled, nil)
        expect.equal(seen.decision, "AlreadyApplied", "the last run is the one that counts")
    end)
end
