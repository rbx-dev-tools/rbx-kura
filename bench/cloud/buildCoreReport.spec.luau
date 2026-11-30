local CloudTypes = require("./CloudTypes")
local CoreRunTypes = require("../realcore/CoreRunTypes")
local SpecTypes = require("../spec/SpecTypes")
local buildCoreReport = require("./buildCoreReport")
local formatCoreReport = require("./formatCoreReport")

local CLEANED: CloudTypes.Cleanup = { deleted = { "rbxpd-ci.player.test.v1.rgh-1234567890-1" }, failed = {} }

local function event(role: string, scenario: string, name: string, fields: CoreRunTypes.Fields): CoreRunTypes.Event
    return { kind = "event", role = role, scenario = scenario, name = name, n = 1, at = 1000, t = 1, fields = fields }
end

local function task(role: string, state: string): CloudTypes.CoreTask
    return { role = role, state = state, error = nil, seconds = 120 }
end

-- A run in which nothing was played: every scenario is undecided, and the roles say they ended.
local function quiet(roles: { string }): { CoreRunTypes.Event }
    local events: { CoreRunTypes.Event } = {}
    for _, role in roles do
        table.insert(events, event(role, "run", "done", { seconds = 120 }))
    end
    return events
end

return function(spec: SpecTypes.Spec)
    spec.test("undecided scenarios do not fail a run whose tasks ended and whose stores are gone", function(expect)
        local report = buildCoreReport("r", { task("A", "COMPLETE") }, quiet({ "A" }), 0, CLEANED, false)
        expect.truthy(report.ok)
        expect.equal(report.judgement.reports[1].verdict, "inconclusive")
    end)

    spec.test("a task that did not end, or that never sent its last event, fails the run", function(expect)
        expect.equal(buildCoreReport("r", { task("A", "TIMEOUT") }, quiet({ "A" }), 0, CLEANED, false).ok, false)
        expect.equal(buildCoreReport("r", { task("A", "COMPLETE") }, quiet({}), 0, CLEANED, false).ok, false)
    end)

    spec.test("a defect the library reported fails the run and is listed", function(expect)
        local events = quiet({ "A" })
        table.insert(events, event("A", "run", "report.fail", { message = "a listener threw" }))
        local report = buildCoreReport("r", { task("A", "COMPLETE") }, events, 0, CLEANED, false)
        expect.equal(report.ok, false)
        expect.equal(report.judgement.defects, { "A: a listener threw" })
        expect.truthy(
            string.find(formatCoreReport(report), "Defect the library reported, A: a listener threw", 1, true) ~= nil
        )
    end)

    spec.test("a failed scenario fails the run, with its evidence in the report", function(expect)
        local events = quiet({ "A" })
        table.insert(events, event("A", "handoff", "begin", {}))
        table.insert(events, event("A", "handoff", "end", { ok = false, problem = "it | threw" }))
        local report = buildCoreReport("r", { task("A", "COMPLETE") }, events, 0, CLEANED, false)
        expect.equal(report.ok, false)
        local markdown = formatCoreReport(report)
        expect.truthy(string.find(markdown, "| handoff | fail | the part of A threw: it \\| threw", 1, true), markdown)
        expect.truthy(string.find(markdown, "**FAILED**", 1, true) ~= nil)
    end)

    spec.test("a store left behind, or none found after tasks that wrote, fails the run", function(expect)
        local left: CloudTypes.Cleanup = { deleted = {}, failed = { "rbxpd-ci.sync.test.v1.rgh-1234567890-1" } }
        local none: CloudTypes.Cleanup = { deleted = {}, failed = {} }
        expect.equal(buildCoreReport("r", { task("A", "COMPLETE") }, quiet({ "A" }), 0, left, false).ok, false)
        expect.equal(buildCoreReport("r", { task("A", "COMPLETE") }, quiet({ "A" }), 0, none, false).ok, false)
        expect.truthy(buildCoreReport("r", { task("A", "COMPLETE") }, quiet({ "A" }), 0, none, true).ok, "simulated")
    end)
end
