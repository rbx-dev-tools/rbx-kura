local ScenarioTypes = require("../scenarios/ScenarioTypes")
local SpecTypes = require("../spec/SpecTypes")
local abandonRun = require("../scenarios/abandonRun")
local failureOfRun = require("./failureOfRun")

-- What `abandonRun` raises for this reason.
local function raised(reason: ScenarioTypes.RunAbandoned): unknown
    local caught: unknown = nil
    xpcall(function()
        abandonRun(reason)
    end, function(problem: unknown)
        caught = problem
    end)
    return caught
end

return function(spec: SpecTypes.Spec)
    spec.test("an abandoned run fails with its kind and its measure", function(expect)
        local timeLimit = raised({ kind = "timeLimit", scenario = "soup", seed = 3, seconds = 301.5 })
        expect.equal(
            failureOfRun("soup", 3, timeLimit),
            { kind = "timeLimit", scenario = "soup", seed = 3, seconds = 301.5 }
        )
        local heapLimit = raised({ kind = "heapLimit", scenario = "soup", seed = 3, megabytes = 1500 })
        expect.equal(
            failureOfRun("soup", 3, heapLimit),
            { kind = "heapLimit", scenario = "soup", seed = 3, megabytes = 1500 }
        )
        local notAtRest = raised({ kind = "notAtRest", scenario = "soup", seed = 3, virtualSeconds = 172800 })
        expect.equal(
            failureOfRun("soup", 3, notAtRest),
            { kind = "notAtRest", scenario = "soup", seed = 3, virtualSeconds = 172800 }
        )
    end)

    spec.test("an abandoned run still reads as a sentence where it is printed", function(expect)
        local problem = raised({ kind = "heapLimit", scenario = "soup", seed = 3, megabytes = 1500.7 })
        expect.equal(tostring(problem), "scenario soup, seed 3: abandoned at 1500 MB of heap")
    end)

    spec.test("any other error is an error of the run, as text", function(expect)
        expect.equal(
            failureOfRun("soup", 4, "boom"),
            { kind = "runError", scenario = "soup", seed = 4, message = "boom" }
        )
        local lookalike = failureOfRun("soup", 4, { kind = "timeLimit" })
        expect.equal(lookalike.kind, "runError", "a table that only looks like an abandoned run")
    end)
end
