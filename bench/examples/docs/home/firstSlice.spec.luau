local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local firstSlice = require("./firstSlice")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("the update is read back and saved", function(expect)
        local world = Testing.createMemoryWorld()
        local playerData = PlayerData.createPlayerData({ services = world.server("a"), game = "docs", dataVersion = 1 })
        local held, coins = firstSlice(playerData, USER)
        expect.equal(held, { balance = 0 }, "what was read before the update")
        expect.equal(playerData.read(USER, coins), { balance = 10 })
        expect.equal(playerData.saveAsync(USER), "Saved")
        expect.equal(world.failures, {})
    end)
end
