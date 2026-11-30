local SpecTypes = require("../spec/SpecTypes")
local SweepTypes = require("./SweepTypes")
local decodeFailure = require("./decodeFailure")
local describeFailure = require("./describeFailure")
local serde = require("@lune/serde")
local withExactNumbers = require("../libraries/withExactNumbers")

-- One failure of every kind.
local EVERY: { SweepTypes.RunFailure } = {
    { kind = "runError", scenario = "soup", seed = 1, message = "a thread threw" },
    { kind = "timeLimit", scenario = "soup", seed = 2, seconds = 300.25 },
    { kind = "heapLimit", scenario = "soup", seed = 3, megabytes = 1 / 3 },
    { kind = "notAtRest", scenario = "soup", seed = 4, virtualSeconds = 172800 },
    { kind = "died", scenario = "soup", seed = 5, code = 5, errors = "broken" },
    { kind = "died", scenario = "soup", seed = 6, errors = "" },
    { kind = "killed", scenario = "soup", seed = 7, afterSeconds = 330 },
    { kind = "unreadable", scenario = "soup", seed = 8, line = "@outcome {", problem = "not JSON" },
    { kind = "wrongRun", scenario = "soup", seed = 9, answeredScenario = "soup", answeredSeed = 10 },
    { kind = "cannotStart", scenario = "soup", seed = 11, program = "lune", problem = "not found" },
    { kind = "lostWorker", scenario = "soup", seed = 12, problem = "broken pipe" },
    { kind = "neverRun", scenario = "soup", seed = 13 },
}

local function encode(failure: unknown): string
    return serde.encode("json", withExactNumbers(failure))
end

return function(spec: SpecTypes.Spec)
    spec.test("reads back a failure of every kind as it was written", function(expect)
        for _, failure in EVERY do
            local back = decodeFailure(encode(failure))
            expect.equal(back, failure, failure.kind)
            expect.truthy(#describeFailure(back) > 0, `{failure.kind} reads as a sentence`)
        end
    end)

    spec.test("refuses an unknown kind, a missing field and a field of another kind", function(expect)
        expect.fails(function()
            decodeFailure(encode({ kind = "melted", scenario = "soup", seed = 1 }))
        end, "an unknown kind")
        expect.fails(function()
            decodeFailure(encode({ kind = "timeLimit", scenario = "soup", seed = 1 }))
        end, "no seconds")
        expect.fails(function()
            decodeFailure(encode({ kind = "neverRun", scenario = "soup", seed = 1, seconds = 3 }))
        end, "seconds on a seed never run")
        expect.fails(function()
            decodeFailure("{not json")
        end, "not JSON")
    end)
end
