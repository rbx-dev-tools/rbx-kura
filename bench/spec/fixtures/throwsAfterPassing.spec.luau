-- A fixture of the spec runner: the test passes, but a thread it deferred throws once the test is
-- over, outside anything the runner catches. Lune reports the error and exits with 1.
local SpecTypes = require("../SpecTypes")
local task = require("@lune/task")

return function(spec: SpecTypes.Spec)
    spec.test("passes and leaves a thread that throws", function(expect)
        task.defer(function()
            error("raised by a thread the test left behind")
        end)
        expect.equal(1, 1)
    end)
end
