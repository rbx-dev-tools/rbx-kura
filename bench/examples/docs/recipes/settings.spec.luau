local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local settingsRecipe = require("./settings")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("settings load on two servers at once, and a change saved on one reaches the next load", function(expect)
        local world = Testing.createMemoryWorld()
        local a = settingsRecipe(world.server("a"))
        local b = settingsRecipe(world.server("b"))
        local onA = a.playerData.loadAsync(USER)
        expect.truthy(onA.ok)
        local onB = b.playerData.loadAsync(USER)
        expect.truthy(onB.ok, "no lock: the second server does not wait")
        expect.equal(a.setMusic(USER, 2), nil)
        expect.equal(a.playerData.read(USER, a.settings), { music = 1, language = "en" })
        if onA.ok then
            a.playerData.releaseAsync(onA.value)
        end
        if onB.ok then
            b.playerData.releaseAsync(onB.value)
        end
        local again = b.playerData.loadAsync(USER)
        expect.truthy(again.ok)
        expect.equal(b.playerData.read(USER, b.settings), { music = 1, language = "en" })
    end)
end
