local Kura = require("../../../../src")
local Receipts = require("../../../../modules/receipts")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local requirePackages = require("./requirePackages")

return function(spec: SpecTypes.Spec)
    spec.test("the core and a module, required by their aliases, make a store with receipts", function(expect)
        local world = Testing.createMemoryWorld()
        local library = table.clone(Kura)
        library.createStore = function(config: Kura.Config): Kura.Store
            local given = table.clone(config)
            given.services = world.server("a")
            return Kura.createStore(given)
        end
        local _, receipts = requirePackages(library, Receipts)
        expect.equal(type(receipts.processAsync), "function")
        expect.equal(world.failures, {})
    end)
end
