local CloudTypes = require("./CloudTypes")
local RealTypes = require("../conformance/real/RealTypes")
local SpecTypes = require("../spec/SpecTypes")
local compareResults = require("./compareResults")

local function real(name: string, status: "pass" | "fail" | "skipped", message: string?): RealTypes.CaseRecord
    return { kind = "case", name = name, status = status, message = message, seconds = 2, errors = {} }
end

local function fake(name: string, ok: boolean, message: string?): CloudTypes.FakeResult
    return { name = name, ok = ok, message = message }
end

return function(spec: SpecTypes.Spec)
    spec.test("a case that passes on both sides passes", function(expect)
        local rows = compareResults({ "a" }, { real("a", "pass") }, { fake("a", true) })
        expect.equal(rows, { { name = "a", verdict = "pass", detail = "", seconds = 2 } })
    end)

    spec.test("a case the real service fails and the fake passes is a divergence", function(expect)
        local rows = compareResults({ "a" }, { real("a", "fail", "value: expected 1, got 2") }, { fake("a", true) })
        expect.equal(rows[1].verdict, "divergence")
        expect.equal(rows[1].detail, "real: value: expected 1, got 2; fake: pass")
    end)

    spec.test("a case the real service passes and the fake fails is a divergence too", function(expect)
        local rows = compareResults({ "a" }, { real("a", "pass") }, { fake("a", false, "boom") })
        expect.equal(rows[1].verdict, "divergence")
        expect.equal(rows[1].detail, "real: pass; fake: boom")
    end)

    spec.test("a case that fails on both sides fails", function(expect)
        local rows = compareResults({ "a" }, { real("a", "fail", "x") }, { fake("a", false, "y") })
        expect.equal(rows[1].verdict, "fail")
        expect.equal(rows[1].detail, "real: x; fake: y")
    end)

    spec.test("a skipped case keeps its reason, whatever the fake says", function(expect)
        local rows = compareResults({ "a" }, { real("a", "skipped", "needs faults") }, {})
        expect.equal(rows[1].verdict, "skipped")
        expect.equal(rows[1].detail, "needs faults")
    end)

    spec.test("a case the task never reported is missing, and the order is the list's", function(expect)
        local rows = compareResults({ "a", "b", "c" }, { real("c", "pass"), real("a", "pass") }, {
            fake("a", true),
            fake("b", true),
            fake("c", true),
        })
        expect.equal(rows[1].verdict, "pass")
        expect.equal(rows[2].name, "b")
        expect.equal(rows[2].verdict, "missing")
        expect.equal(rows[3].verdict, "pass")
    end)
end
