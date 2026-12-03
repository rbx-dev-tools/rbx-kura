local SpecTypes = require("../../../spec/SpecTypes")

return function(spec: SpecTypes.Spec)
    spec.test("the test the page shows passes", function(expect)
        local passed = require("./oldRecord")
        expect.equal(passed, true)
    end)
end
