-- Write 1, row by row (design 6.1).
local RecordTypes = require("../record/RecordTypes")
local SessionTypes = require("./SessionTypes")
local SliceTypes = require("../slices/SliceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local acquireTransform = require("./acquireTransform")
local writeRecord = require("../record/writeRecord")

local MINE, THEIRS = "job-b#4", "job-a#1"
local WRITTEN: RecordTypes.Written = { owner = false }
local HOLDER: SessionTypes.Holder = { sessionId = THEIRS, epoch = 3, renewCount = 7 }

local function input(
    observed: SessionTypes.Holder?,
    due: boolean,
    refuse: SliceTypes.LoadRefusal?,
    quiet: boolean?,
    basis: number?
): SessionTypes.AcquireInput
    return {
        sessionId = MINE,
        observed = observed,
        lease = 30,
        due = due,
        -- The epoch of the records below, unless a case says otherwise.
        basis = basis or 3,
        request = quiet ~= true,
        written = WRITTEN,
        place = 1234567890,
        at = 1800000000,
        prepare = function(_: RecordTypes.Record): SliceTypes.Prepared
            return {
                ok = refuse == nil,
                reason = refuse,
                data = { coins = { balance = 1 } },
                versions = {},
                serializers = {},
                held = {},
                migrated = {},
            }
        end,
    }
end

local function stored(sessionId: string?, release: RecordTypes.ReleaseRequest?, epoch: number?): { [string]: unknown }
    return writeRecord({
        format = 2,
        data = { coins = { balance = 12 } },
        meta = {
            owner = { sessionId = sessionId, epoch = epoch or 3, renewCount = 7 },
            release = release,
            written = WRITTEN,
        },
        zones = {},
    })
end

return function(spec: SpecTypes.Spec)
    spec.test("an absent key gives a new record at epoch 1, with no data", function(expect)
        local record, seen = acquireTransform(input(nil, false, nil, nil, 0), nil)
        expect.equal(seen.outcome, "Acquired")
        expect.equal(
            if record then record.meta.owner else nil,
            { sessionId = MINE, epoch = 1, renewCount = 0, lease = 30 }
        )
        expect.equal(if record then record.data else nil, {})
    end)

    spec.test("a free record is taken: epoch up, counter back to 0, data untouched", function(expect)
        local record, seen = acquireTransform(input(nil, false, nil), stored(nil, nil))
        expect.equal(seen.outcome, "Acquired")
        expect.equal(seen.adopted, false)
        expect.equal(
            if record then record.meta.owner else nil,
            { sessionId = MINE, epoch = 4, renewCount = 0, lease = 30 }
        )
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
        expect.equal(
            if record then record.meta.owner else nil,
            { sessionId = MINE, epoch = 4, renewCount = 0, lease = 30 }
        )
        expect.equal(if record then record.meta.release else "kept", nil, "the request is cleared")
    end)

    spec.test("a quiet load asks nothing of a holder, and takes over only the very one it watched", function(expect)
        local record, seen = acquireTransform(input(nil, false, nil, true), stored(THEIRS, nil))
        expect.equal(record, nil, "no request is written")
        expect.equal(seen.outcome, "Waiting")
        expect.equal(seen.holder, HOLDER, "the holder to watch")
        expect.equal((acquireTransform(input(HOLDER, false, nil, true), stored(THEIRS, nil))), nil, "not due: nothing")
        local renewed: SessionTypes.Holder = { sessionId = THEIRS, epoch = 3, renewCount = 6 }
        local moved, saw = acquireTransform(input(renewed, true, nil, true), stored(THEIRS, nil))
        expect.equal(moved, nil, "the holder renewed since it was watched: nothing, not even a request")
        expect.equal(saw.outcome, "Waiting")
        local taken, took = acquireTransform(input(HOLDER, true, nil, true), stored(THEIRS, nil))
        expect.equal(took.outcome, "Acquired")
        expect.equal(
            if taken then taken.meta.owner else nil,
            { sessionId = MINE, epoch = 4, renewCount = 0, lease = 30 }
        )
        local free, got = acquireTransform(input(nil, false, nil, true), stored(nil, nil))
        expect.equal(got.outcome, "Acquired", "a record nobody holds is taken as by any load")
        expect.equal(if free then free.meta.owner.sessionId else nil, MINE)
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
    spec.test("a late copy takes nothing once the key left the epoch it was decided on", function(expect)
        -- Read free in epoch 3; the retry of the same load took epoch 4 and released it.
        local record, seen = acquireTransform(input(nil, false, nil), stored(nil, nil, 4))
        expect.equal(record, nil, "the session has ended: no lock for it")
        expect.equal(seen.outcome, "Waiting")
        expect.equal(seen.holder, nil, "nobody to watch: the next turn reads again")
        expect.equal(seen.epoch, 4)
        -- Another server took it and gave it back meanwhile.
        expect.equal((acquireTransform(input(nil, false, nil), stored(nil, nil, 6))), nil)
        -- A takeover that landed after the taker's own session ended.
        expect.equal((acquireTransform(input(HOLDER, true, nil), stored(nil, nil, 4))), nil, "a late takeover")
        -- Read while a record was there; the key was removed since (an erasure).
        local removed, gone = acquireTransform(input(nil, false, nil), nil)
        expect.equal(removed, nil, "nothing is created")
        expect.equal(gone.outcome, "Waiting")
    end)

    spec.test("the epoch read is all it takes: a held record and an adopted one are as before", function(expect)
        -- Held in another epoch than the read: still asked, still watched.
        local held = stored(THEIRS, nil, 4)
        local record, seen = acquireTransform(input(nil, false, nil), held)
        expect.equal(seen.outcome, "Waiting")
        expect.equal(if record then record.meta.release else nil, { target = THEIRS, targetEpoch = 4, by = MINE })
        -- An earlier copy of this load took epoch 4: adopted, whatever the read saw.
        local _, adopted = acquireTransform(input(nil, false, nil), stored(MINE, nil, 4))
        expect.equal(adopted.outcome, "Acquired")
        expect.equal(adopted.adopted, true)
        expect.equal(adopted.epoch, 4)
    end)
end
