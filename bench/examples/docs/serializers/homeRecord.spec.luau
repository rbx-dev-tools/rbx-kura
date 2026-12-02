local SpecTypes = require("../../../spec/SpecTypes")
local homeRecord = require("./homeRecord")
local openStore = require("../openStore")

local roblox = require("@lune/roblox") :: any -- its typings declare none of its datatypes

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("the named fields go through their serializer, the others are stored as they are", function(expect)
        local opened = openStore()
        local home = homeRecord(opened.store, roblox.Vector3)
        expect.truthy(opened.store.loadAsync(USER).ok)
        home.update(USER, function(data)
            return { name = data.name, spawn = data.spawn, lamps = { roblox.Vector3.new(1, 2, 3) } }
        end)
        expect.equal(opened.store.saveAsync(USER), "Saved")
        expect.equal(
            opened.stored(USER).data,
            { home = { name = "Home", spawn = { 0, 5, 0 }, lamps = { { 1, 2, 3 } } } }
        )
        expect.equal(opened.world.failures, {})
    end)
end
