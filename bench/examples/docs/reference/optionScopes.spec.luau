local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local declare = require("./optionScopes")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("each scope takes its options, and both operations work", function(expect)
        local world = Testing.createMemoryWorld()
        local game = declare(world.server("a"))
        expect.truthy(game.playerData.loadAsync(USER).ok)
        expect.truthy(game.playerData.apply(USER, game.place, { id = "p1", kind = 3 }).ok)
        expect.equal(game.playerData.read(USER, game.plots), { parts = { p1 = 3 } })
        expect.truthy(game.playerData.apply(USER, game.clear, nil).ok)
        expect.equal(game.playerData.read(USER, game.plots), { parts = {} })
        expect.equal(world.failures, {})
        expect.equal(world.warnings, {})
    end)
end
