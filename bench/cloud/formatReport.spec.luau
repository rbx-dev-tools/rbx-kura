local CloudTypes = require("./CloudTypes")
local SpecTypes = require("../spec/SpecTypes")
local formatReport = require("./formatReport")
local hasText = require("../libraries/hasText")

local REPORT: CloudTypes.Report = {
    runId = "gh-1234567890-1",
    simulated = false,
    ok = false,
    taskState = "COMPLETE",
    taskError = nil,
    taskSeconds = 81.4,
    rows = {
        { name = "set then get", verdict = "pass", detail = "", seconds = 1.2 },
        { name = "refuses", verdict = "divergence", detail = "real: a | b\nsecond line; fake: pass", seconds = 3 },
        { name = "needs faults", verdict = "skipped", detail = "needs faults", seconds = 0 },
    },
    measures = {
        {
            kind = "measure",
            name = "callCosts",
            question = "Q4",
            fake = "both at the call",
            status = "measured",
            reading = "a cancelled call took 1",
            fields = { spent = 1 },
            seconds = 2,
        },
        {
            kind = "measure",
            name = "experienceBudget",
            question = "Q2",
            fake = "fails at once",
            status = "skipped",
            reading = "not measured",
            fields = {},
            seconds = 0,
        },
    },
    notes = { { kind = "note", case = "buffers", text = "zeros 1024: zbase64 | 58 bytes" } },
    errors = { { op = "SetAsync", message = "104: Cannot store Array in data store." } },
    unreadable = 0,
    outside = { sent = 40, failed = 0 },
    cleanup = { deleted = { "rbxpd-ci_gh-1234567890-1_cases" }, failed = {} },
}

return function(spec: SpecTypes.Spec)
    spec.test("the report has a line per case with its verdict", function(expect)
        local text = formatReport(REPORT)
        expect.truthy(hasText(text, "Run `gh-1234567890-1`: **FAILED**. Cases: 1 pass, 1 divergence, 1 skipped."))
        expect.truthy(hasText(text, "| set then get | pass | 1.2 |  |"))
        expect.truthy(hasText(text, "| needs faults | skipped | 0.0 | needs faults |"))
    end)

    spec.test("a detail cannot break the table", function(expect)
        local text = formatReport(REPORT)
        expect.truthy(hasText(text, "| refuses | divergence | 3.0 | real: a \\| b second line; fake: pass |"))
    end)

    spec.test("a measurement shows its reading next to what the fake does, then its numbers", function(expect)
        local text = formatReport(REPORT)
        expect.truthy(hasText(text, "| callCosts | Q4 | measured | a cancelled call took 1 | both at the call |"))
        expect.truthy(hasText(text, '`callCosts`: `{"spent":1}`'))
        expect.truthy(not hasText(text, "`experienceBudget`: "), "no numbers for a measurement that has none")
    end)

    spec.test("the notes of the cases are listed with their case", function(expect)
        local text = formatReport(REPORT)
        expect.truthy(hasText(text, "- `buffers`: zeros 1024: zbase64 \\| 58 bytes"))
    end)

    spec.test("the error texts and the cleanup are reported", function(expect)
        local text = formatReport(REPORT)
        expect.truthy(hasText(text, "- SetAsync: `104: Cannot store Array in data store.`"))
        expect.truthy(hasText(text, "Stores deleted: 1. Stores left behind: 0."))
        expect.truthy(hasText(text, "40 sent, 0 refused"))
        expect.truthy(not hasText(text, "The first write that raised"), "no error when none raised")
    end)

    spec.test("the first outside write that raised is reported with its stack", function(expect)
        local report = table.clone(REPORT)
        report.outside = { sent = 40, failed = 1, firstProblem = "the transport broke\nwriteOutside:12" }
        local text = formatReport(report)
        expect.truthy(hasText(text, "40 sent, 1 refused"), text)
        expect.truthy(hasText(text, "  The first write that raised:\n\n  ```text\n  the transport broke\n"), text)
        expect.truthy(hasText(text, "  writeOutside:12\n  ```"), text)
    end)
end
