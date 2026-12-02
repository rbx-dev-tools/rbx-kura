local GamePasses = require("../../../../modules/gamePasses")
local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local createPasses = require("./gamePasses")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a trial unlocks the bonus and grants nothing; the purchase grants the sword once", function(expect)
        local world = Testing.createMemoryWorld()
        local owned = false
        local store = Kura.createStore({ services = world.server("game"), storeName = "docs" })
        local armory = store.slice<<{ swords: { string } }>>({ key = "armory", default = { swords = {} } })
        local game = createPasses(store, armory, function(_: number, _: number): GamePasses.Ownership
            return { owned = owned, active = true }
        end)
        expect.truthy(store.loadAsync(USER).ok)
        expect.equal(game.passes.status(USER, "vip"), "Trial")
        expect.equal(game.coinsFor(USER, 10), 20, "a trial unlocks the bonus")
        expect.equal(store.read(USER, armory), { swords = {} }, "and grants nothing")
        owned = true
        game.purchaseFinished(USER, true)
        game.purchaseFinished(USER, true)
        expect.equal(game.passes.owns(USER, "vip"), true)
        expect.equal(store.read(USER, armory), { swords = { "vip-sword" } }, "granted once")
        expect.equal(world.failures, {})
    end)
end
