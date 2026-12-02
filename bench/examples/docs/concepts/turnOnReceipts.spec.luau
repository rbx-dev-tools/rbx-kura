local Kura = require("../../../../src")
local Receipts = require("../../../../modules/receipts")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local turnOnReceipts = require("./turnOnReceipts")

return function(spec: SpecTypes.Spec)
    spec.test("the module is created on the store and answers its calls", function(expect)
        local world = Testing.createMemoryWorld()
        -- The library as the page's script finds it, with the engine of a server of the world.
        local library = table.clone(Kura)
        library.createStore = function(config: Kura.Config): Kura.Store
            local given = table.clone(config)
            given.services = world.server("a")
            return Kura.createStore(given)
        end
        local _, receipts = turnOnReceipts(library, Receipts)
        expect.equal(type(receipts.handle), "function")
        expect.equal(world.failures, {})
    end)
end
