local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local savedValue = require("./savedValue")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("the operation is applied, read back and saved", function(expect)
        local world = Testing.createMemoryWorld()
        -- The library as the page's script finds it, with the engine of a server of the world.
        local library = table.clone(Kura)
        library.createStore = function(config: Kura.Config): Kura.Store
            assert(config.services == nil, "the home page lets the library find the engine")
            local given = table.clone(config)
            given.services = world.server("a")
            return Kura.createStore(given)
        end
        local store, coins, result = savedValue(library, { UserId = USER })
        expect.equal(result, { ok = true, data = { balance = 10 } }, "the answer the page shows")
        expect.equal(store.read(USER, coins), { balance = 10 })
        expect.equal(store.saveAsync(USER), "Saved")
        expect.equal(world.failures, {})
    end)
end
