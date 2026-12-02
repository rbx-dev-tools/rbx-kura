local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local formats = require("./formats")

local roblox = require("@lune/roblox") :: any -- its typings declare none of its datatypes

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a serializer, a migration, the storage and a reset, as the cheat sheet shows them", function(expect)
        local world = Testing.createMemoryWorld()
        local library = table.clone(Kura)
        library.createStore = function(config: Kura.Config): Kura.Store
            local given = table.clone(config)
            given.services = world.server("server-a")
            return Kura.createStore(given)
        end
        local shown = formats(library, roblox.Vector3, false, false, USER)
        expect.equal(shown.where, "roblox")
        expect.equal(shown.reset, { ok = true, value = "Saved" })
        expect.equal(shown.store.read(USER, shown.coins), { balance = 0 })
        local spawn = shown.store.read(USER, shown.spawn)
        expect.truthy(spawn ~= nil and spawn.position == roblox.Vector3.new(0, 5, 0))
        expect.equal(world.failures, {})
    end)
end
