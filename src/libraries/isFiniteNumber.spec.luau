local SpecTypes = require("../../bench/spec/SpecTypes")
local isFiniteNumber = require("./isFiniteNumber")

return function(spec: SpecTypes.Spec)
    spec.test("NaN and both infinities are not finite, every other number is", function(expect)
        for _, value in { 0, -0, 1.5, -2 ^ 53, 1e308, 5e-324 } do
            expect.equal(isFiniteNumber(value), true, tostring(value))
        end
        for _, value in { 0 / 0, math.huge, -math.huge } do
            expect.equal(isFiniteNumber(value), false, tostring(value))
        end
    end)
end
