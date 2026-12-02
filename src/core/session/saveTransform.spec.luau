-- Write 2, row by row (design 6.2).
local RecordTypes = require("../record/RecordTypes")
local SessionTypes = require("./SessionTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local saveTransform = require("./saveTransform")
local writeRecord = require("../record/writeRecord")

local MINE = "job-a#1"
local WRITTEN: RecordTypes.Written = { build = "1", server = "job-a", place = 1234567890, at = 1800000000 }

local function input(revision: number, release: boolean): SessionTypes.SaveInput
    return {
        sessionId = MINE,
        epoch = 3,
        lease = 30,
        revision = revision,
        slices = { coins = { balance = revision } },
        -- The session mode writes every declared slice, changed or not.
        changed = {},
        versions = { coins = 2 },
        serializers = { coins = 1 },
        isNewerData = function(_: RecordTypes.Meta): boolean
            return false
        end,
        release = release,
        handoff = false,
        releaseRevisions = if release then { [revision] = true } else {},
        savedRevision = 0,
        written = WRITTEN,
        owner = true,
        mergeZones = function(zones: { [string]: unknown }): { [string]: unknown }
            return zones
        end,
    }
end

-- A stored record held by `sessionId` at `epoch`, whose last write is `last`.
local function stored(sessionId: string?, epoch: number, last: RecordTypes.LastSession?): { [string]: unknown }
    return writeRecord({
        format = 2,
        data = { coins = { balance = 0 }, seasonPass = { tier = 3 } },
        meta = {
            owner = { sessionId = sessionId, epoch = epoch, renewCount = 7 },
            lastSession = last,
            versions = { coins = 1, seasonPass = 4 },
            serializers = { seasonPass = 2 },
            written = WRITTEN,
        },
        zones = { inbox = { gift = 1 } },
    })
end

return function(spec: SpecTypes.Spec)
    spec.test("the owner saves: its slices, the counter, its revision; the rest is kept", function(expect)
        local record, seen = saveTransform(input(5, false), stored(MINE, 3, { session = MINE, revision = 4 }))
        expect.equal(seen.outcome, "Saved")
        expect.equal(seen.stored, 4)
        if record == nil then
            error("the owner's save wrote nothing")
        end
        expect.equal(record.data, { coins = { balance = 5 }, seasonPass = { tier = 3 } }, "unknown slices stay")
        expect.equal(record.meta.owner, { sessionId = MINE, epoch = 3, renewCount = 8, lease = 30 })
        expect.equal(record.meta.lastSession, { session = MINE, revision = 5 })
        expect.equal(record.meta.versions, { coins = 2, seasonPass = 4 }, "each slice written carries its numbers")
        expect.equal(record.meta.serializers, { coins = 1, seasonPass = 2 }, "and the others keep theirs")
        expect.equal(record.zones, { inbox = { gift = 1 } }, "zones of modules are carried through")
    end)

    spec.test("a save that releases removes the owner and keeps the epoch", function(expect)
        local record = saveTransform(input(5, true), stored(MINE, 3, nil))
        expect.equal(if record then record.meta.owner else nil, { epoch = 3, renewCount = 8 })
    end)

    spec.test("only the release of a teleport marks the owner handoff (design 35.4)", function(expect)
        local teleport = input(5, true)
        teleport.handoff = true
        local record = saveTransform(teleport, stored(MINE, 3, nil))
        expect.equal(if record then record.meta.owner else nil, { epoch = 3, renewCount = 8, handoff = true })
        local save = input(5, false)
        save.handoff = true
        local kept = saveTransform(save, stored(MINE, 3, nil))
        expect.equal(if kept then kept.meta.owner.handoff else nil, nil, "a save that keeps the record")
    end)

    spec.test("an absent value, another session, another epoch or an absent lock is not owned", function(expect)
        local values: { unknown } =
            { stored("job-b#1", 3, nil), stored(MINE, 4, nil), stored(nil, 3, nil), { format = 9 } }
        for _, value in values do
            local record, seen = saveTransform(input(5, false), value)
            expect.equal(record, nil)
            expect.equal(seen.outcome, "NotOwned")
        end
        local record, seen = saveTransform(input(5, false), nil)
        expect.equal(record, nil)
        expect.equal(seen.outcome, "NotOwned")
    end)

    spec.test("a copy of an old save that lands late writes nothing", function(expect)
        local record, seen = saveTransform(input(4, false), stored(MINE, 3, { session = MINE, revision = 6 }))
        expect.equal(record, nil)
        expect.equal(seen.outcome, "Saved", "a later revision of this session is in the key")
    end)

    spec.test("a release that landed is recognised without an owner", function(expect)
        local retry = input(6, true)
        retry.releaseRevisions[5] = true
        local record, seen = saveTransform(retry, stored(nil, 3, { session = MINE, revision = 5 }))
        expect.equal(record, nil)
        expect.equal(seen.outcome, "Saved")
        expect.equal(seen.releaseLanded, true)
        -- Taken by another server that has not saved yet: the key still shows the release.
        local _, taken = saveTransform(retry, stored("job-b#2", 4, { session = MINE, revision = 5 }))
        expect.equal(taken.releaseLanded, true)
        -- Released by this session, then taken and released by another: nothing is claimed.
        local _, other = saveTransform(retry, stored(nil, 4, { session = "job-b#2", revision = 5 }))
        expect.equal(other.outcome, "NotOwned")
    end)

    spec.test("a release request for this session is reported and stays; another is dropped", function(expect)
        local asked = stored(MINE, 3, nil)
        asked.meta = writeRecord({
            format = 2,
            data = {},
            meta = {
                owner = { sessionId = MINE, epoch = 3, renewCount = 7 },
                release = { target = MINE, targetEpoch = 3, by = "job-b#9" },
            },
            zones = {},
        }).meta
        local record, seen = saveTransform(input(1, false), asked)
        expect.equal(seen.requested, true)
        expect.equal(if record then record.meta.owner.sessionId else nil, MINE, "the save does not release by itself")
        expect.truthy(record ~= nil and record.meta.release ~= nil, "the request stays in the key")
        local released = saveTransform(input(1, true), asked)
        expect.equal(if released then released.meta.release else "kept", nil, "the release clears it")
    end)

    spec.test("a confirmed write missing from the key is reported lost", function(expect)
        local late = input(9, false)
        late.savedRevision = 8
        local record, seen = saveTransform(late, stored(MINE, 3, { session = MINE, revision = 6 }))
        expect.equal(record, nil)
        expect.equal(seen.lost, true)
    end)
end
