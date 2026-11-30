local SpecTypes = require("../../spec/SpecTypes")
local summarize = require("./summarize")

return function(spec: SpecTypes.Spec)
    spec.test("median, quartiles and extremes, whatever the order", function(expect)
        expect.equal(summarize({ 5, 1, 4, 2, 3 }), { median = 3, low = 1, high = 5, q1 = 2, q3 = 4 })
        expect.equal(summarize({ 1, 2 }).median, 1.5)
        expect.equal(summarize({}), { median = 0, low = 0, high = 0, q1 = 0, q3 = 0 })
    end)

    spec.test("the list given is not reordered", function(expect)
        local values = { 3, 1, 2 }
        summarize(values)
        expect.equal(values, { 3, 1, 2 })
    end)
end
