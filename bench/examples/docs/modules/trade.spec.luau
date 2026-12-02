local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local declareTrade = require("./trade")

local SELLER, BUYER = 1234567890, 1234567891

return function(spec: SpecTypes.Spec)
    spec.test("a sale happens whole or not at all, decided in the built-in store", function(expect)
        local world = Testing.createMemoryWorld()
        local playerData = PlayerData.createPlayerData({ services = world.server("a"), game = "docs", dataVersion = 1 })
        local market = declareTrade(playerData)
        expect.truthy(playerData.loadAsync(SELLER).ok)
        expect.truthy(playerData.loadAsync(BUYER).ok)
        playerData.apply(SELLER, market.take, { id = "sword-1" })
        playerData.apply(BUYER, market.earn, 30)

        local poor = market.sell(SELLER, BUYER, "sword-1", 50)
        expect.equal(poor.status(), "failed")
        expect.equal(playerData.read(SELLER, market.swords), { owned = { ["sword-1"] = true } })

        local trade = market.sell(SELLER, BUYER, "sword-1", 30)
        world.advance(30)
        expect.equal(trade.status(), "done")
        expect.equal(playerData.read(SELLER, market.coins), { balance = 30 })
        expect.equal(playerData.read(BUYER, market.coins), { balance = 0 })
        expect.equal(playerData.read(BUYER, market.swords), { owned = { ["sword-1"] = true } })
        expect.equal(market.transactions.busy(BUYER), false)
        -- The decision key was written in the store the naming function gives, then removed.
        expect.equal(playerData.host.storeName("decisions"), "docs.decisions.prod.v1")
        expect.equal(world.counts["transactions.decisionRemovals"], 1)
        expect.equal(world.stored("docs.decisions.prod.v1", trade.id), nil)
        expect.equal(market.transactions.outcome(trade.id, { SELLER, BUYER }), "applied")
        expect.equal(world.failures, {})
    end)
end
