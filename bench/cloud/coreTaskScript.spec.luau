local SpecTypes = require("../spec/SpecTypes")
local coreTaskScript = require("./coreTaskScript")

return function(spec: SpecTypes.Spec)
    spec.test("the run and the role come first, as a local the source reads", function(expect)
        local script = coreTaskScript("return OPTIONS.role", { runId = "gh-1234567890-1", role = "B" })
        expect.equal(script, 'local OPTIONS = { runId = "gh-1234567890-1", role = "B" }\nreturn OPTIONS.role')
    end)

    spec.test("neither can break out of its string", function(expect)
        local script = coreTaskScript("", { runId = 'x" } error("in") --', role = 'A"' })
        expect.truthy(string.find(script, [[runId = "x\" } error(\"in\") --"]], 1, true), "the run id is quoted")
        expect.truthy(string.find(script, [[role = "A\""]], 1, true), "the role is quoted")
    end)
end
