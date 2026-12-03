-- Which ids can name the record a call gives value to (`host.checkTarget`).
local SpecTypes = require("../../../bench/spec/SpecTypes")
local checkTargetId = require("./checkTargetId")

return function(spec: SpecTypes.Spec)
    spec.test("user ids and record ids pass, the test players of Studio only in Studio", function(expect)
        local good: { unknown } = { 1, 1234567890, 999999999999, "plot-17" }
        for _, id in good do
            expect.equal(checkTargetId(id, false), nil, tostring(id))
        end
        expect.equal(checkTargetId(-1, true), nil)
        expect.truthy(checkTargetId(-1, false), "no negative id outside Studio")
        expect.truthy(checkTargetId(0, true), "0 is nobody")
        local bad: { unknown } =
            { "", "a.b", " 12 ", "-5", "1.5", "slot/u1234567890.sfarm", {}, true, string.rep("a", 60) }
        for _, id in bad do
            expect.truthy(checkTargetId(id, false), tostring(id))
        end
    end)
end
