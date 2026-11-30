local SpecTypes = require("../../spec/SpecTypes")
local createRecordingExpect = require("./createRecordingExpect")
local observeSemantics = require("./observeSemantics")

return function(spec: SpecTypes.Spec)
    spec.test("in Lune, every fact of the Luau table case holds, and the case runs to its end", function(expect)
        local checks = observeSemantics()
        expect.truthy(#checks >= 20, "every fact is reported")
        for _, check in checks do
            expect.truthy(check.ok, `{check.what}: {check.detail}`)
        end
        expect.equal(checks[#checks].what, "the case ran to its end")
    end)

    spec.test("the recording helper writes down what does not hold, and goes on", function(expect)
        local checks = {}
        local helper = createRecordingExpect(checks)
        helper.equal(1, 2, "one is two")
        helper.truthy(false, "false")
        local message = helper.fails(function() end, "an error")
        helper.fails(function()
            error("broken", 1)
        end, "a raise")
        helper.near(1, 1.05, 0.1, "near")
        expect.equal(message, "")
        expect.equal(checks[1], { what = "one is two", ok = false, detail = "1" })
        expect.equal(checks[2].ok, false)
        expect.equal(checks[3], { what = "an error", ok = false, detail = "no error" })
        expect.equal(checks[4], { what = "a raise", ok = true, detail = "broken" }, "without the place of the error")
        expect.equal(checks[5].ok, true)
    end)
end
