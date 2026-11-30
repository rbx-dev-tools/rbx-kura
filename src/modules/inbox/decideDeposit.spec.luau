local InboxTypes = require("./InboxTypes")
local RecordTypes = require("../../core/record/RecordTypes")
local ServiceTypes = require("../../core/services/ServiceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local decideDeposit = require("./decideDeposit")
local depositTransform = require("./depositTransform")
local readRecord = require("../../core/record/readRecord")

local SOURCE, TARGET = "player/u1234567890", "player/u2345678901"
local LIMITS: InboxTypes.Limits = { inboxMaxEntries = 4, inboxMaxPerSender = 2, outboxMaxEntries = 20 }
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
        migrations = {},
    }
    for name, zone in zones do
        meta[name] = zone
    end
    return { format = 1, data = { coins = { balance = 10 } }, meta = meta }
end

return function(spec: SpecTypes.Spec)
    spec.test("an absent key gets a record with no owner and the entry", function(expect)
        local decision, record = decideDeposit(nil, entry(1), LIMITS, WRITTEN)
        expect.equal(decision, "Added")
        assert(record ~= nil, "no record")
        expect.equal(record.meta.owner, { epoch = 0, renewCount = 0 })
        expect.equal(record.data, {})
        expect.equal(record.zones.inbox, { [SOURCE .. "#1"] = entry(1) })
    end)

    spec.test("the entry joins the inbox and nothing else moves", function(expect)
        local before =
            stored({ inbox = { ["player/u3456789012#2"] = entry(2, "player/u3456789012") }, sent = { x = 1 } })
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
            ["player/u3456789012#2"] = entry(2, "player/u3456789012"),
            [SOURCE .. "#1"] = entry(1),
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
