local SpecTypes = require("../../../spec/SpecTypes")

return function(spec: SpecTypes.Spec)
    spec.test("the declarations the page checks do not collide", function(expect)
        local passed = require("./declarations")
        expect.equal(passed, true)
    end)
end
