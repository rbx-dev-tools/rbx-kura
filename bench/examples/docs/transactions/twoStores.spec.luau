local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local twoStores = require("./twoStores")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a player and a world chest in two stores: one trade, both records or neither", function(expect)
        local world = Testing.createMemoryWorld()
        local services = world.server("a")
        local players = Kura.createStore({ services = services, storeName = "mygame" })
        local worlds = Kura.createStore({ services = services, storeName = "mygameworlds" })
        local game = twoStores(players, worlds)
        expect.truthy(players.loadAsync(USER).ok)
        expect.truthy(worlds.loadAsync("plot1").ok)
        game.bag.update(USER, function()
            return { items = { gem = true } }
        end)

        local refused = game.putInChest(USER, "plot1", "sword")
        expect.equal(refused.result(), { ok = false, reason = "Refused", detail = "NotThere" })

        local moved = game.putInChest(USER, "plot1", "gem")
        world.advance(5)
        expect.equal(moved.result(), { ok = true })
        expect.equal(players.read(USER, game.bag), { items = {} })
        expect.equal(worlds.read("plot1", game.chest), { items = { gem = true } })
        -- The decision went to the store of the first instance, and is gone.
        expect.equal(world.stored("mygame.decisions", moved.id), nil)
        expect.equal(game.transactions.outcomeAsync(moved.id, { USER, "plot1" }), "applied")
        expect.equal(world.failures, {})
    end)
end
