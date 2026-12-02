local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local rateLimit = require("./rateLimit")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("three signs pass at once, the fourth is refused with Limited and changes nothing", function(expect)
        local world = Testing.createMemoryWorld()
        local playerData = PlayerData.createPlayerData({ services = world.server("a"), game = "docs", dataVersion = 1 })
        local signs = rateLimit(playerData)
        local loaded = playerData.loadAsync(USER)
        expect.truthy(loaded.ok)
        expect.equal(signs.limit.remaining(USER), 3)
        for index = 1, 3 do
            expect.equal(signs.writeSign(USER, `sign {index}`), nil)
        end
        expect.equal(signs.writeSign(USER, "sign 4"), "Limited")
        expect.equal(signs.limit.remaining(USER), 0)
        if loaded.ok then
            playerData.releaseAsync(loaded.value)
        end
    end)
end
