local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local memoryPlay = require("./memoryPlay")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a memory store starts every server from the defaults and keeps nothing", function(expect)
        local world = Testing.createMemoryWorld()
        local first = memoryPlay(world.server("play-1"))
        expect.equal(first.store.storage(), "memory")
        local loaded = first.store.loadAsync(USER)
        expect.truthy(loaded.ok)
        first.coins.update(USER, function(data)
            return { balance = data.balance + 50 }
        end)
        if loaded.ok then
            expect.equal(first.store.releaseAsync(loaded.value), "Saved")
        end
        local name = first.store.nameOf(USER)
        expect.equal(world.stored(name.store, name.key), nil, "nothing in the data stores")
        -- The next Play: a new server, with memory stores of its own.
        local second = memoryPlay(world.server("play-2"))
        expect.truthy(second.store.loadAsync(USER).ok)
        expect.equal(second.store.read(USER, second.coins), { balance = 0 }, "the default again")
        expect.equal(world.failures, {})
    end)
end
