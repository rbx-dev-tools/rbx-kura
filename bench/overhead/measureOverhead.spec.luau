-- The six measures of `lune run overhead`: the records the library wrote, and what bounds them.
local OverheadFormat = require("./OverheadFormat")
local OverheadTypes = require("./OverheadTypes")
local SpecTypes = require("../spec/SpecTypes")
local measureOverhead = require("./measureOverhead")

local function partOf(measure: OverheadTypes.Measure, path: string): number
    for _, part in measure.parts do
        if part.path == path then
            return part.bytes
        end
    end
    return 0
end

return function(spec: SpecTypes.Spec)
    spec.test("each library is measured fresh, typical and worst, each case larger", function(expect)
        local measures = measureOverhead()
        expect.equal(#measures, 6)
        for start = 1, 4, 3 do
            local fresh, typical, worst = measures[start], measures[start + 1], measures[start + 2]
            expect.equal({ fresh.case, typical.case, worst.case }, { "fresh", "typical", "worst" })
            expect.truthy(fresh.overhead < typical.overhead, `{fresh.library}: typical over fresh`)
            expect.truthy(typical.overhead < worst.overhead, `{fresh.library}: worst over typical`)
        end
    end)

    spec.test("a fresh record of the core keeps the lock, the last session, the writer and the clock", function(expect)
        local fresh = measureOverhead()[1]
        local paths: { string } = {}
        for _, part in fresh.parts do
            table.insert(paths, part.path)
        end
        table.sort(paths)
        expect.equal(paths, { "format", "meta.clock", "meta.lastSession", "meta.owner", "meta.written" })
        expect.truthy(fresh.overhead < 1024, `under a kilobyte ({fresh.overhead})`)
    end)

    spec.test("the typical hour leaves its purchases, its partners and its order, and nothing waiting", function(expect)
        local typical = measureOverhead()[2]
        for _, path in { "meta.receipts", "meta.sent", "meta.applied", "meta.ordersDone" } do
            expect.truthy(partOf(typical, path) > 0, `{path} is kept`)
        end
        for _, path in { "meta.inbox", "meta.outbox", "meta.orders", "meta.parked" } do
            expect.equal(partOf(typical, path), 0, `{path} is empty once applied`)
        end
    end)

    spec.test("every bound full stays under an eighth of a key", function(expect)
        local worst = measureOverhead()[3]
        expect.truthy(worst.overhead < OverheadFormat.LIMIT_BYTES / 8, `{worst.overhead} bytes`)
    end)
end
