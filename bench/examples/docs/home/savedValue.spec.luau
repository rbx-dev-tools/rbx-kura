local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local savedValue = require("./savedValue")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("the operation is applied, read back and saved", function(expect)
        local world = Testing.createMemoryWorld()
        -- The library as the page's script finds it, with the engine of a server of the world.
        local library = table.clone(PlayerData)
        library.createPlayerData = function(config: PlayerData.Config): PlayerData.PlayerData
            assert(config.services == nil, "the home page lets the library find the engine")
            local given = table.clone(config)
            given.services = world.server("a")
            return PlayerData.createPlayerData(given)
        end
        local playerData, coins = savedValue(library, { UserId = USER })
        expect.equal(playerData.read(USER, coins), { balance = 10 })
        expect.equal(playerData.saveAsync(USER), "Saved")
        expect.equal(world.failures, {})
    end)
end
