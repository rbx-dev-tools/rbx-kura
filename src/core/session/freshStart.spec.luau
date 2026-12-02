-- The clearing of write 1 under `freshOnJoin` (design 35.4), rule by rule: pure.
local RecordTypes = require("../record/RecordTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local freshStart = require("./freshStart")
local readVisit = require("../record/readVisit")

local WRITTEN: RecordTypes.Written = { build = "1", server = "job-a", place = 1234567890, at = 1800000000 }

local function stored(handoff: boolean?, visit: string?): RecordTypes.Record
    local zones: { [string]: unknown } = { receipts = { ["1234567890_a"] = 1 } }
    if visit ~= nil then
        zones.fresh = { visit = visit }
    end
    return {
        format = 2,
        data = { coins = { balance = 12 }, other = { kept = true } },
        meta = {
            owner = { epoch = 3, renewCount = 7, handoff = handoff },
            versions = { coins = 2 },
            serializers = { coins = 1 },
            written = WRITTEN,
        },
        zones = zones,
    }
end

return function(spec: SpecTypes.Spec)
    spec.test("no rule keeps the record", function(expect)
        expect.equal(freshStart(nil, stored(nil, nil)), nil)
    end)

    spec.test("a profile is cleared on a join and kept after a teleport", function(expect)
        local cleared = freshStart({ by = "handoff", visit = "job-b#1" }, stored(nil, "job-z#9"))
        expect.truthy(cleared ~= nil, "a join clears")
        if cleared ~= nil then
            expect.equal(cleared.data, {}, "every slice goes, those of other places too")
            expect.equal(cleared.meta.versions, nil)
            expect.equal(cleared.meta.serializers, nil)
            expect.equal(readVisit(cleared.zones), "job-b#1", "the visit is this load's")
            expect.equal(cleared.zones.receipts, { ["1234567890_a"] = 1 }, "the zones of the modules stay")
            expect.equal(cleared.meta.owner.epoch, 3, "the owner is write 1's to change")
        end
        expect.equal(freshStart({ by = "handoff", visit = "job-b#1" }, stored(true, "job-z#9")), nil)
    end)

    spec.test("a slot is kept in its visit and cleared in another", function(expect)
        expect.equal(freshStart({ by = "visit", visit = "job-z#9" }, stored(nil, "job-z#9")), nil)
        local cleared = freshStart({ by = "visit", visit = "job-z#9" }, stored(true, "job-y#2"))
        expect.truthy(cleared ~= nil, "the mark of a teleport does not keep a slot of another visit")
        if cleared ~= nil then
            expect.equal(readVisit(cleared.zones), "job-z#9")
        end
        expect.truthy(freshStart({ by = "visit", visit = "job-z#9" }, stored(nil, nil)) ~= nil, "no visit yet")
    end)
end
