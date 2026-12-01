-- A fixture of the spec runner: one test passes, then the file returns, leaving a thread that
-- declares a failing test half a second later, once the runner has read and counted the results.
-- The late declaration raises in that thread, and Lune exits with 1 after the summary.
local SpecTypes = require("../SpecTypes")
local task = require("@lune/task")

return function(spec: SpecTypes.Spec)
    spec.test("passes", function(expect)
        expect.equal(1, 1)
    end)
    task.delay(0.5, function()
        spec.test("late", function(expect)
            expect.equal(1, 2, "a test declared after its file returned")
        end)
    end)
end
