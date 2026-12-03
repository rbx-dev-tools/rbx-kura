local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local createCooldown = require("./cooldown")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a second request inside the cooldown is refused with Limited, one after it passes", function(expect)
        local world = Testing.createMemoryWorld()
        local store = Kura.createStore({ services = world.server("a"), storeName = "docs" })
        local wave = store.slice({ key = "waves", default = { count = 0 } })
        local hello = wave.operation({
            name = "Emotes.wave",
            run = function(data, _: nil)
                return { count = data.count + 1 }, nil
            end,
        })
        local stop = createCooldown(store, {
            operations = { "Emotes.wave" },
            seconds = 5,
            clock = world.server("a").clocks.clock,
        })
        local loaded = store.loadAsync(USER)
        expect.truthy(loaded.ok)
        expect.truthy(store.apply(USER, hello, nil).ok)
        local again = store.apply(USER, hello, nil)
        expect.equal(if again.ok then nil else again.reason, "Limited")
        world.advance(6)
        expect.truthy(store.apply(USER, hello, nil).ok)
        expect.equal(store.read(USER, wave), { count = 2 })
        stop()
        expect.truthy(store.apply(USER, hello, nil).ok)
        if loaded.ok then
            store.releaseAsync(loaded.value)
        end
        expect.equal(world.failures, {})
    end)
end
