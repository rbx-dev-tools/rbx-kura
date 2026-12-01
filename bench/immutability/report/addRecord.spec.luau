local SpecTypes = require("../../spec/SpecTypes")
local addRecord = require("./addRecord")
local createResults = require("./createResults")
local parseStudyLines = require("./parseStudyLines")
local serde = require("@lune/serde")

local function decode(json: string): unknown
    return serde.decode("json", json)
end

local TIME = 'IMMUTABILITY-RECORD {"kind":"time","task":2,"variant":"native","group":"inventory",'
    .. '"row":"inventory (2 000), wear","option":"A","batch":40,"rounds":[70.5,71,"x"],"heap":[32.5]}'

return function(spec: SpecTypes.Spec)
    spec.test("records are read from the prefixed lines, once each, in order", function(expect)
        local records = parseStudyLines({ "chatter", TIME, "IMMUTABILITY-RECORD {broken", TIME }, decode)
        expect.equal(#records, 2, "the repeated line counts once; the broken one is kept as unreadable")
        local results = createResults()
        for _, record in records do
            addRecord(results, record)
        end
        expect.equal(results.unreadable, 1)
        expect.equal(#results.times, 1)
        local time = results.times[1]
        expect.equal(time.task, 2)
        expect.equal(time.variant, "native")
        expect.equal(time.rounds, { 70.5, 71, 0 }, "a value that is not a number reads as zero")
        expect.equal(time.heap, { 32.5 })
    end)

    spec.test("each kind lands in its list; a record without its fields is unreadable", function(expect)
        local results = createResults()
        addRecord(results, { kind = "meta", task = 1, variant = "plain", luau = "Luau", rounds = 21, items = 2000 })
        addRecord(results, { kind = "probe", variant = "native", seconds = { 0.01, 0.02 } })
        addRecord(
            results,
            { kind = "shape", operation = "wear", kept = { A = 3, x = "y" }, seen = { A = 1 }, drafts = 3 }
        )
        addRecord(results, { kind = "check", variant = "plain", what = "a fact", ok = true, detail = "yes" })
        addRecord(results, { kind = "end", task = 1, seconds = 90, stopped = "deadline" })
        addRecord(results, { kind = "time", option = "A" })
        addRecord(results, { kind = "unknown" })
        addRecord(results, 42)
        expect.equal(results.metas[1].items, 2000)
        expect.equal(results.metas[1].tables, 0)
        expect.equal(results.probes[1].seconds, { 0.01, 0.02 })
        expect.equal(results.shapes[1].kept, { A = 3 })
        expect.equal(results.checks[1].ok, true)
        expect.equal(results.ends[1].stopped, "deadline")
        expect.equal(results.unreadable, 3)
    end)
end
