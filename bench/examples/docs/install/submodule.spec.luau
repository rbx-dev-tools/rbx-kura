local SpecTypes = require("../../../spec/SpecTypes")
local submodule = require("./submodule")

return function(spec: SpecTypes.Spec)
    spec.test("the core and a module are found by their folders", function(expect)
        local Kura, Receipts = submodule()
        expect.equal(type(Kura.createStore), "function")
        expect.equal(type(Receipts.create), "function")
    end)
end
