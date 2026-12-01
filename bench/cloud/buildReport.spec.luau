local CloudTypes = require("./CloudTypes")
local RealTypes = require("../conformance/real/RealTypes")
local SpecTypes = require("../spec/SpecTypes")
local buildReport = require("./buildReport")

local NAMES = { "a", "b" }
local FAKE: { CloudTypes.FakeResult } = { { name = "a", ok = true }, { name = "b", ok = true } }
local OUTSIDE: CloudTypes.OutsideStats = { sent = 10, failed = 0 }
local CLEANED: CloudTypes.Cleanup = { deleted = { "rbxpd-ci_gh-1234567890-1_cases" }, failed = {} }

local function case(name: string, status: "pass" | "fail", errors: { RealTypes.SeenError }?): RealTypes.CaseRecord
    return { kind = "case", name = name, status = status, message = nil, seconds = 1, errors = errors or {} }
end

local function ran(state: string): CloudTypes.TaskRun
    return { state = state, error = nil, lines = {}, seconds = 60 }
end

local function output(cases: { RealTypes.CaseRecord }, done: boolean): CloudTypes.Output
    return { cases = cases, measures = {}, notes = {}, done = done, unreadable = 0 }
end

return function(spec: SpecTypes.Spec)
    spec.test("a run is good when the task ended, every case passed and the stores are gone", function(expect)
        local both = output({ case("a", "pass"), case("b", "pass") }, true)
        expect.truthy(buildReport("r", NAMES, ran("COMPLETE"), both, FAKE, OUTSIDE, CLEANED, false).ok)
    end)

    spec.test("a divergence, a missing case or a task that did not end fails the run", function(expect)
        local diverged = output({ case("a", "pass"), case("b", "fail") }, true)
        expect.truthy(not buildReport("r", NAMES, ran("COMPLETE"), diverged, FAKE, OUTSIDE, CLEANED, false).ok)
        local missing = output({ case("a", "pass") }, true)
        expect.truthy(not buildReport("r", NAMES, ran("COMPLETE"), missing, FAKE, OUTSIDE, CLEANED, false).ok)
        local both = output({ case("a", "pass"), case("b", "pass") }, false)
        expect.truthy(not buildReport("r", NAMES, ran("COMPLETE"), both, FAKE, OUTSIDE, CLEANED, false).ok, "no end")
        both.done = true
        expect.truthy(not buildReport("r", NAMES, ran("FAILED"), both, FAKE, OUTSIDE, CLEANED, false).ok, "failed")
    end)

    spec.test("stores left behind, or not found after a task that wrote, fail the run", function(expect)
        local both = output({ case("a", "pass"), case("b", "pass") }, true)
        local left: CloudTypes.Cleanup = { deleted = {}, failed = { "rbxpd-ci_gh-1234567890-1_cases" } }
        expect.truthy(not buildReport("r", NAMES, ran("COMPLETE"), both, FAKE, OUTSIDE, left, false).ok)
        local none: CloudTypes.Cleanup = { deleted = {}, failed = {} }
        expect.truthy(not buildReport("r", NAMES, ran("COMPLETE"), both, FAKE, OUTSIDE, none, false).ok)
        expect.truthy(buildReport("r", NAMES, ran("COMPLETE"), both, FAKE, OUTSIDE, none, true).ok, "simulated")
    end)

    spec.test("the error texts of the cases are listed once each", function(expect)
        local raised = { op = "SetAsync", message = "104: Cannot store Array in data store." }
        local other = { op = "UpdateAsync", message = "104: Cannot store Array in data store." }
        local both = output({ case("a", "pass", { raised, raised }), case("b", "pass", { other, raised }) }, true)
        local report = buildReport("r", NAMES, ran("COMPLETE"), both, FAKE, OUTSIDE, CLEANED, false)
        expect.equal(report.errors, { raised, other })
    end)
end
