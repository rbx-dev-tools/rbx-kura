-- The zone `tx` read back from its stored form (design 38.3): an outcome is `n` applied or `-n`
-- aborted, the count is the highest `n` kept, and `Prepared.by` is read from the id. Only this
-- form is read (design 38.4): what a 1.x build stored is skipped or ignored.
local SpecTypes = require("../../bench/spec/SpecTypes")
local readPrepared = require("./readPrepared")
local readZone = require("./readZone")

local function future(id: string): { [string]: unknown }
    return { id = id, participants = { "player/u1234567890" }, steps = {}, slices = { "coins" }, at = 7 }
end

return function(spec: SpecTypes.Spec)
    spec.test("an outcome is n when applied and -n when aborted, the count the highest n", function(expect)
        local zone = readZone({ resolved = { ["job.4"] = 4, ["job.6"] = -6, ["job.5"] = 5 } })
        expect.equal(zone.resolved, {
            ["job.4"] = { outcome = "applied", n = 4 },
            ["job.5"] = { outcome = "applied", n = 5 },
            ["job.6"] = { outcome = "aborted", n = 6 },
        })
        expect.equal(zone.count, 6, "an aborted outcome counts by its n")
        expect.equal(zone.pending, nil)
        expect.equal(zone.foreign, nil)
    end)

    spec.test("an absent or empty zone has no outcome and a count of 0", function(expect)
        local values: { unknown } = { {}, { resolved = {} }, { resolved = "none" }, "not a zone", 12 }
        table.insert(values, 1, false)
        for _, value in values do
            local zone = readZone(value)
            expect.equal(zone.resolved, {})
            expect.equal(zone.count, 0)
        end
        expect.equal(readZone(nil).count, 0, "no zone")
    end)

    spec.test("what a 1.x build stored is not read: its outcomes are forgotten, its count ignored", function(expect)
        local zone = readZone({
            count = 40,
            resolved = {
                ["old.1"] = { n = 1, outcome = "applied" },
                ["old.2"] = { n = 2, outcome = "aborted" },
                ["job.3"] = -3,
            },
        })
        expect.equal(zone.resolved, { ["job.3"] = { outcome = "aborted", n = 3 } }, "the old tables skipped")
        expect.equal(zone.count, 3, "the stored count is not read")
        expect.equal(readZone({ count = 9, resolved = { ["old.9"] = { n = 9, outcome = "applied" } } }).count, 0)
    end)

    spec.test("a value that is neither n nor -n is skipped", function(expect)
        local zone = readZone({
            resolved = {
                zero = 0,
                half = 1.5,
                minusHalf = -0.5,
                nan = 0 / 0,
                huge = math.huge,
                word = "applied",
                yes = true,
                [3] = 2,
                ["job.1"] = 1,
            },
        })
        expect.equal(zone.resolved, { ["job.1"] = { outcome = "applied", n = 1 } })
        expect.equal(zone.count, 1)
    end)

    spec.test("by is the id up to its last dot, never a stored by", function(expect)
        local stored = future("8f14e45f-ceea-467f-a2b1-6c3d1a9e7b20.12")
        stored.by = "someone else"
        local prepared = readPrepared(stored)
        expect.equal(prepared and prepared.by, "8f14e45f-ceea-467f-a2b1-6c3d1a9e7b20")
        local dotted = readPrepared(future("studio.job.3"))
        expect.equal(dotted and dotted.by, "studio.job", "up to the last dot only")
        local bare = readPrepared(future("t1"))
        expect.equal(bare and bare.by, "", "an id with no dot")
        local empty = readPrepared(future(".1"))
        expect.equal(empty and empty.by, "", "an empty job id")
        local zone = readZone({ pending = future("job.2"), resolved = {} })
        expect.equal(zone.pending and zone.pending.by, "job")
        expect.equal(zone.pending and zone.pending.at, 7)
    end)
end
