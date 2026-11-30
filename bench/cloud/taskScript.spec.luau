local SpecTypes = require("../spec/SpecTypes")
local taskScript = require("./taskScript")

return function(spec: SpecTypes.Spec)
    spec.test("the options come first, as a local the source reads", function(expect)
        local script = taskScript("return OPTIONS.runId", { runId = "gh-1234567890-1", hourWindowSeconds = 75 })
        expect.equal(
            script,
            'local OPTIONS = { runId = "gh-1234567890-1", hourWindowSeconds = 75 }\nreturn OPTIONS.runId'
        )
    end)

    spec.test("a run id cannot break out of its string", function(expect)
        local script = taskScript("", { runId = 'x" } error("in") --', hourWindowSeconds = 0 })
        expect.truthy(string.find(script, [[runId = "x\" } error(\"in\") --"]], 1, true), "quoted")
    end)
end
