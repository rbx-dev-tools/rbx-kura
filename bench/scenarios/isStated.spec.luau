local SpecTypes = require("../spec/SpecTypes")
local adapterFactories = require("../adapters/adapterFactories")
local isStated = require("./isStated")

return function(spec: SpecTypes.Spec)
    spec.test("an adapter with no list claims every requirement, one with a list only those", function(expect)
        local core = adapterFactories.kura()
        expect.truthy(isStated(core, "P1") and isStated(core, "T1"), "the core")
        local listed = table.clone(core)
        listed.states = { "E1", "S1" }
        expect.truthy(isStated(listed, "E1") and isStated(listed, "S1"), "what the list states")
        expect.equal(isStated(listed, "P1"), false, "nothing else")
    end)
end
