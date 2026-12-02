local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local settingsRecipe = require("./settings")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("settings load on two servers at once, and a change saved on one reaches the next load", function(expect)
        local world = Testing.createMemoryWorld()
        local a = settingsRecipe(world.server("a"))
        local b = settingsRecipe(world.server("b"))
        local onA = a.store.loadAsync(USER)
        expect.truthy(onA.ok)
        local onB = b.store.loadAsync(USER)
        expect.truthy(onB.ok, "no lock: the second server does not wait")
        expect.equal(a.setMusic(USER, 2), nil)
        expect.equal(a.store.read(USER, a.settings), { music = 1, language = "en" })
        if onA.ok then
            a.store.releaseAsync(onA.value)
        end
        if onB.ok then
            b.store.releaseAsync(onB.value)
        end
        local again = b.store.loadAsync(USER)
        expect.truthy(again.ok)
        expect.equal(b.store.read(USER, b.settings), { music = 1, language = "en" })
    end)
end
