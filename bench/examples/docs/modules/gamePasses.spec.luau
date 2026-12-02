local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local createPasses = require("./gamePasses")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a trial unlocks the bonus and grants nothing; the purchase grants the sword once", function(expect)
        local world = Testing.createMemoryWorld()
        local owned = false
        local playerData =
            PlayerData.createPlayerData({ services = world.server("game"), game = "docs", dataVersion = 1 })
        local armory = playerData.slice<<{ swords: { string } }>>({ key = "armory", default = { swords = {} } })
        local game = createPasses(playerData, armory, function(_: number, _: number): PlayerData.PassOwnership
            return { owned = owned, active = true }
        end)
        expect.truthy(playerData.loadAsync(USER).ok)
        expect.equal(game.passes.status(USER, "vip"), "Trial")
        expect.equal(game.coinsFor(USER, 10), 20, "a trial unlocks the bonus")
        expect.equal(playerData.read(USER, armory), { swords = {} }, "and grants nothing")
        owned = true
        game.purchaseFinished(USER, true)
        game.purchaseFinished(USER, true)
        expect.equal(game.passes.owns(USER, "vip"), true)
        expect.equal(playerData.read(USER, armory), { swords = { "vip-sword" } }, "granted once")
        expect.equal(world.failures, {})
    end)
end
