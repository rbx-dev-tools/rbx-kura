local SpecTypes = require("../../../spec/SpecTypes")
local gameSpec = require("./gameSpec")

return function(spec: SpecTypes.Spec)
    spec.test("the testing entry loads and makes a memory world", function(expect)
        local world = gameSpec()
        expect.equal(type(world.server), "function")
    end)
end
