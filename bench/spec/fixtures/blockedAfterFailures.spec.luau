-- A fixture of the spec runner, never run by `lune run spec` on its own (the runner skips every
-- `fixtures` folder): two tests fail, then a test suspends its thread with nothing left to resume
-- it, the way a mutant of the core once did. Lune then had no thread to run and exited with 0,
-- before the summary line, so the run looked green.
local SpecTypes = require("../SpecTypes")

return function(spec: SpecTypes.Spec)
    spec.test("passes", function(expect)
        expect.equal(1, 1)
    end)
    spec.test("fails once", function(expect)
        expect.equal(1, 2)
    end)
    spec.test("fails twice", function(expect)
        expect.truthy(false)
    end)
    spec.test("never ends", function()
        coroutine.yield()
    end)
    spec.test("is never declared", function() end)
end
