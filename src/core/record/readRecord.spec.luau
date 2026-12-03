-- The record format 2 (design 30.1): one migration version and one serializer version per slice, each
-- omitted at 0, and a record of format 1 refused as corrupt (design 30.9).
local SpecTypes = require("../../../bench/spec/SpecTypes")
local asTable = require("../../libraries/asTable")
local readRecord = require("./readRecord")
local writeRecord = require("./writeRecord")

local OWNER = { sessionId = "job-a#1", epoch = 3, renewCount = 7 }

local function stored(format: number, meta: { [string]: unknown }): { [string]: unknown }
    local fields: { [string]: unknown } = { owner = OWNER }
    for name, value in meta do
        fields[name] = value
    end
    return { format = format, data = { coins = { balance = 1 } }, meta = fields }
end

return function(spec: SpecTypes.Spec)
    spec.test("the numbers are read, and written back without the zeros", function(expect)
        local record, problem =
            readRecord(stored(2, { versions = { coins = 2, pets = 0 }, serializers = { home = 3 } }))
        expect.equal(problem, nil)
        if record == nil then
            error("not read")
        end
        expect.equal(record.meta.versions, { coins = 2, pets = 0 })
        expect.equal(record.meta.serializers, { home = 3 })
        expect.equal(record.zones, {}, "the numbers are fields of the core, not zones")
        local meta: { [unknown]: unknown } = asTable(writeRecord(record).meta) or {}
        expect.equal(meta.versions, { coins = 2 })
        expect.equal(meta.serializers, { home = 3 })
        local none = readRecord(stored(2, {}))
        expect.equal(none and none.meta.versions, nil)
        local bare: { [unknown]: unknown } = if none then asTable(writeRecord(none).meta) or {} else {}
        expect.equal(bare.versions, nil, "no map is written for a record with no number")
        expect.equal(bare.serializers, nil)
    end)

    spec.test("the mark a teleport once left in a released owner is ignored", function(expect)
        local record = readRecord({
            format = 2,
            data = {},
            meta = { owner = { epoch = 3, renewCount = 7, handoff = true }, fresh = { visit = "job-b#1" } },
        })
        if record == nil then
            error("not read")
        end
        expect.equal(record.meta.owner, { epoch = 3, renewCount = 7 }, "no field of the owner for it")
        expect.equal(record.zones.fresh, { visit = "job-b#1" }, "the old zone is carried as any zone")
    end)

    spec.test("a record of format 1 is corrupt, and one of format 3 newer", function(expect)
        local old, oldProblem = readRecord(stored(1, { migrations = { "coins/first" } }))
        expect.equal(old, nil)
        expect.equal(oldProblem, "Corrupt", "no conversion: stores are wiped before release")
        local _, newer = readRecord(stored(3, {}))
        expect.equal(newer, "NewerData")
    end)

    spec.test("a number that is not a whole number from 0 up is corrupt", function(expect)
        local wrong: { [string]: { [string]: unknown } } = {
            ["a negative version"] = { versions = { coins = -1 } },
            ["a fraction"] = { serializers = { coins = 1.5 } },
            ["a text"] = { versions = { coins = "2" } },
            ["a list"] = { versions = { 2 } },
            ["not a map"] = { serializers = 2 },
            ["not a number"] = { versions = { coins = 0 / 0 } },
        }
        for name, meta in wrong do
            local _, problem = readRecord(stored(2, meta))
            expect.equal(problem, "Corrupt", name)
        end
    end)
end
