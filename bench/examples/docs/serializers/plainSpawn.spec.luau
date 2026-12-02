local SpecTypes = require("../../../spec/SpecTypes")
local openStore = require("../openStore")
local plainSpawn = require("./plainSpawn")

local roblox = require("@lune/roblox") :: any -- its typings declare none of its datatypes

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("the slice keeps three numbers and the game gets its Vector3 back", function(expect)
        local opened = openStore()
        local back = plainSpawn(opened.store, roblox.Vector3, { UserId = USER })
        expect.truthy(back() == roblox.Vector3.new(10, 5, 2), "the Vector3 comes back")
        expect.equal(opened.store.saveAsync(USER), "Saved")
        local record = opened.stored(USER)
        expect.equal(record.data, { spawn = { x = 10, y = 5, z = 2 } }, "the stored form the page shows")
        expect.equal(opened.world.failures, {})
    end)
end
