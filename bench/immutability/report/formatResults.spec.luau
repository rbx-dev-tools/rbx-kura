local ImmutTypes = require("../ImmutTypes")
local SpecTypes = require("../../spec/SpecTypes")
local addRecord = require("./addRecord")
local createResults = require("./createResults")
local fillSection = require("./fillSection")
local formatResults = require("./formatResults")

local function time(task: number, variant: string, option: string, value: number): { [string]: unknown }
    return {
        kind = "time",
        task = task,
        variant = variant,
        group = "inventory",
        row = "inventory (2 000), wear",
        option = option,
        batch = 10,
        rounds = { value, value * 1.1, value * 0.9 },
        heap = { 30 * 1024, 32 * 1024, -5 },
    }
end

local function build(records: { { [string]: unknown } }): ImmutTypes.Results
    local results = createResults()
    for _, record in records do
        addRecord(results, record)
    end
    return results
end

local function has(lines: { string }, part: string): boolean
    for _, line in lines do
        if string.find(line, part, 1, true) then
            return true
        end
    end
    return false
end

local ENGINE = build({
    { kind = "meta", task = 1, variant = "plain", luau = "Luau", rounds = 3, items = 2000, tables = 12349 },
    { kind = "probe", task = 1, variant = "plain", seconds = { 0.04, 0.04 } },
    { kind = "probe", task = 1, variant = "native", seconds = { 0.01, 0.01 } },
    time(1, "plain", "A", 50),
    time(2, "plain", "A", 100),
    time(1, "native", "A", 25),
    { kind = "check", task = 1, variant = "plain", what = "freeze twice", ok = true, detail = "already frozen" },
    { kind = "check", task = 1, variant = "native", what = "freeze twice", ok = false, detail = "no error" },
    { kind = "shape", task = 1, operation = "wear", kept = { A = 3 }, seen = { A = 1 }, drafts = 3 },
    { kind = "shape", task = 2, operation = "wear", kept = { A = 4 }, seen = { A = 1 }, drafts = 3 },
    { kind = "end", task = 1, seconds = 120 },
})
local LUNE = build({
    time(1, "plain", "A", 70),
    { kind = "check", task = 1, variant = "plain", what = "freeze twice", ok = true, detail = "already frozen" },
})
local FILE: ImmutTypes.ResultsFile = {
    suite = "immutability-engine",
    simulated = false,
    tasks = { { state = "COMPLETE", error = nil, seconds = 130 } },
    records = {},
}

return function(spec: SpecTypes.Spec)
    spec.test("the report gives every source its table, and how they compare", function(expect)
        local lines = formatResults(FILE, ENGINE, LUNE, "###")
        expect.truthy(has(lines, "| Lune: slice, operation | A |"), "the Lune table")
        expect.truthy(has(lines, "| engine --!native: slice, operation |"), "the native table")
        expect.truthy(has(lines, "| inventory (2 000), wear | 70.0 ±5% |"), "median and spread")
        expect.truthy(has(lines, "ratio 4.00: native code generation took effect"), "the probe")
        expect.truthy(has(lines, "is 2.00 for the median cell, 2.00 at most"), "the servers apart")
        expect.truthy(has(lines, "| A | 1.04 | 1.04 | 1.04 | 1 |"), "engine over Lune: 72.5 pooled over 70")
        expect.truthy(has(lines, "| inventory (2 000), wear | 32.0 |"), "the largest heap round, in KB")
        expect.truthy(has(lines, "Counted differently: task 2, wear."), "a task that counted otherwise")
        expect.truthy(
            has(lines, "- freeze twice: Lune saw `already frozen`, engine --!native saw `no error`"),
            "a fact seen otherwise"
        )
        expect.truthy(has(lines, "| freeze twice | holds | holds | **does not** |"), "the facts table")
    end)

    spec.test("a probe with no gain says native code did not take effect", function(expect)
        local engine = build({
            { kind = "probe", task = 1, variant = "plain", seconds = { 0.04 } },
            { kind = "probe", task = 1, variant = "native", seconds = { 0.039 } },
        })
        expect.truthy(has(formatResults(FILE, engine, nil, "##"), "did **not** take effect"), "verdict")
    end)

    spec.test("the report replaces what lies between the markers, and only that", function(expect)
        local document = "# Title\n\n<!-- a -->\npending\n<!-- b -->\n\nafter\n"
        expect.equal(
            fillSection(document, "<!-- a -->", "<!-- b -->", "tables"),
            "# Title\n\n<!-- a -->\n\ntables\n\n<!-- b -->\n\nafter\n"
        )
        local again = fillSection(document, "<!-- a -->", "<!-- b -->", "first") :: string -- found above
        expect.equal(
            fillSection(again, "<!-- a -->", "<!-- b -->", "tables"),
            fillSection(document, "<!-- a -->", "<!-- b -->", "tables")
        )
        expect.equal(fillSection("no markers", "<!-- a -->", "<!-- b -->", "x"), nil)
    end)
end
