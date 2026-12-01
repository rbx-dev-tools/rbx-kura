local SpecFormat = require("./SpecFormat")
local SpecTypes = require("./SpecTypes")
local specExitCode = require("./specExitCode")

local function summary(files: number, started: number, passed: number, failed: number, unfinished: number)
    local made: SpecTypes.Summary =
        { files = files, started = started, passed = passed, failed = failed, unfinished = {} }
    for index = 1, unfinished do
        local left: SpecTypes.FileRun = {
            path = `fixture{index}`,
            phase = "timedOut",
            results = {},
            started = 0,
            current = nil,
            problem = nil,
        }
        table.insert(made.unfinished, left)
    end
    return made
end

return function(spec: SpecTypes.Spec)
    spec.test("only a run with every file finished and no failure passes", function(expect)
        expect.equal(specExitCode(summary(3, 10, 10, 0, 0)), SpecFormat.EXIT.passed)
        expect.equal(specExitCode(summary(3, 10, 9, 1, 0)), SpecFormat.EXIT.failed)
        expect.equal(specExitCode(summary(3, 10, 9, 1, 1)), SpecFormat.EXIT.unfinished, "unfinished over failed")
        expect.equal(specExitCode(summary(3, 10, 10, 0, 1)), SpecFormat.EXIT.unfinished)
    end)

    spec.test("a test started and never counted fails the run", function(expect)
        expect.equal(specExitCode(summary(3, 11, 10, 0, 0)), SpecFormat.EXIT.unfinished)
    end)

    spec.test("an empty run is refused", function(expect)
        expect.equal(specExitCode(summary(0, 0, 0, 0, 0)), SpecFormat.EXIT.refused)
    end)
end
