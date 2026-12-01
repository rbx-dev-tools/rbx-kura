-- A fixture of the spec runner: one test passes, then the file throws while declaring the next,
-- outside any test. The tests after the error never run, so the file did not finish.
local SpecTypes = require("../SpecTypes")

return function(spec: SpecTypes.Spec)
    spec.test("passes", function(expect)
        expect.equal(1, 1)
    end)
    error("raised between two tests")
end
