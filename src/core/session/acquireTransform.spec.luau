-- Write 1, row by row (design 6.1).
local RecordTypes = require("../record/RecordTypes")
local SessionTypes = require("./SessionTypes")
local SliceTypes = require("../slices/SliceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local acquireTransform = require("./acquireTransform")
local writeRecord = require("../record/writeRecord")

local MINE, THEIRS = "job-b#4", "job-a#1"
local WRITTEN: RecordTypes.Written = { build = "1", server = "job-b", place = 1234567890, at = 1800000000 }
local HOLDER: SessionTypes.Holder = { sessionId = THEIRS, epoch = 3, renewCount = 7 }

local function input(
    observed: SessionTypes.Holder?,
    due: boolean,
    refuse: SliceTypes.LoadRefusal?
): SessionTypes.AcquireInput
    return {
        sessionId = MINE,
        observed = observed,
        due = due,
        written = WRITTEN,
        prepare = function(_: RecordTypes.Record): SliceTypes.Prepared
            return { ok = refuse == nil, reason = refuse, data = { coins = { balance = 1 } }, migrations = {} }
        end,
    }
end

local function stored(sessionId: string?, release: RecordTypes.ReleaseRequest?): { [string]: unknown }
    return writeRecord({
        format = 1,
        data = { coins = { balance = 12 } },
        meta = {
            owner = { sessionId = sessionId, epoch = 3, renewCount = 7 },
            release = release,
            migrations = {},
            written = WRITTEN,
        },
        zones = {},
    })
end

return function(spec: SpecTypes.Spec)
    spec.test("an absent key gives a new record at epoch 1, with no data", function(expect)
        local record, seen = acquireTransform(input(nil, false, nil), nil)
        expect.equal(seen.outcome, "Acquired")
        expect.equal(if record then record.meta.owner else nil, { sessionId = MINE, epoch = 1, renewCount = 0 })
        expect.equal(if record then record.data else nil, {})
    end)

    spec.test("a free record is taken: epoch up, counter back to 0, data untouched", function(expect)
        local record, seen = acquireTransform(input(nil, false, nil), stored(nil, nil))
        expect.equal(seen.outcome, "Acquired")
        expect.equal(seen.adopted, false)
        expect.equal(if record then record.meta.owner else nil, { sessionId = MINE, epoch = 4, renewCount = 0 })
        expect.equal(if record then record.data else nil, { coins = { balance = 12 } }, "write 1 never writes data")
    end)

    spec.test("a held record gets a request that names its target, once", function(expect)
        local record, seen = acquireTransform(input(nil, false, nil), stored(THEIRS, nil))
        expect.equal(seen.outcome, "Waiting")
        expect.equal(seen.holder, HOLDER)
        expect.equal(if record then record.meta.owner.sessionId else nil, THEIRS, "the owner is untouched")
        expect.equal(if record then record.meta.release else nil, { target = THEIRS, targetEpoch = 3, by = MINE })
        local again =
            acquireTransform(input(nil, false, nil), stored(THEIRS, { target = THEIRS, targetEpoch = 3, by = MINE }))
        expect.equal(again, nil, "a request already there is not written twice")
    end)

    spec.test("a takeover needs the wait and the very holder observed", function(expect)
        local value = stored(THEIRS, { target = THEIRS, targetEpoch = 3, by = MINE })
        expect.equal((acquireTransform(input(HOLDER, false, nil), value)), nil, "not due: nothing")
        local renewed: SessionTypes.Holder = { sessionId = THEIRS, epoch = 3, renewCount = 6 }
        expect.equal((acquireTransform(input(renewed, true, nil), value)), nil, "the counter moved: nothing")
        local record, seen = acquireTransform(input(HOLDER, true, nil), value)
        expect.equal(seen.outcome, "Acquired")
        expect.equal(if record then record.meta.owner else nil, { sessionId = MINE, epoch = 4, renewCount = 0 })
        expect.equal(if record then record.meta.release else "kept", nil, "the request is cleared")
    end)

    spec.test("a record this session already holds is adopted, with nothing written", function(expect)
        local record, seen = acquireTransform(input(nil, false, nil), stored(MINE, nil))
        expect.equal(record, nil)
        expect.equal(seen.outcome, "Acquired")
        expect.equal(seen.adopted, true)
    end)

    spec.test("a refusal comes before the lock, whoever holds the record", function(expect)
        for _, value in { stored(nil, nil), stored(THEIRS, nil) } do
            local record, seen = acquireTransform(input(nil, false, "NewerData"), value)
            expect.equal(record, nil)
            expect.equal(seen.outcome, "Refused")
            expect.equal(seen.reason, "NewerData")
        end
        local corrupt, why = acquireTransform(input(nil, false, nil), { coins = 3 })
        expect.equal(corrupt, nil)
        expect.equal(why.reason, "Corrupt")
        local erased = stored(nil, nil)
        erased.meta = { owner = { epoch = 3, renewCount = 7 }, erased = 1800000000 }
        local _, gone = acquireTransform(input(nil, false, nil), erased)
        expect.equal(gone.reason, "Erased")
    end)
end
