local SpecTypes = require("../../bench/spec/SpecTypes")
local safeRun = require("./safeRun")

local function breakIt()
    error("broken", 0)
end

return function(spec: SpecTypes.Spec)
    spec.test("nil when the function ran to its end, its failure when it raised", function(expect)
        local ran = false
        expect.equal(
            safeRun(function(value: number)
                ran = value == 3
            end, 3),
            nil
        )
        expect.truthy(ran, "the arguments were given")
        local failure = safeRun(function()
            breakIt()
        end)
        expect.truthy(failure ~= nil, "a failure")
        if failure ~= nil then
            expect.equal(failure.message, "broken")
            expect.truthy(string.find(failure.traceback, "breakIt", 1, true) ~= nil, failure.traceback)
        end
    end)
end
