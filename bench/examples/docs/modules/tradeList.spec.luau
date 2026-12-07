local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local tradeList = require("./tradeList")
local tradeSmallest = require("./tradeSmallest")

local SELLER, BUYER = 1234567890, 1234567891

return function(spec: SpecTypes.Spec)
    spec.test("a player's last trades, the oldest first, then the one waiting", function(expect)
        local world = Testing.createMemoryWorld()
        local store = Kura.createStore({ services = world.server("a"), storeName = "mygame" })
        local game = tradeSmallest(store)
        expect.truthy(store.loadAsync(SELLER).ok)
        expect.truthy(store.loadAsync(BUYER).ok)
        game.bag.update(SELLER, function()
            return { coins = 0, swords = { ["sword-1"] = true, ["sword-2"] = true } }
        end)
        game.bag.update(BUYER, function()
            return { coins = 100, swords = {} }
        end)
        expect.equal(tradeList(game.transactions, SELLER), {})

        local first = game.trade(SELLER, BUYER, "sword-1", 30)
        world.advance(5)
        expect.equal(first.id, "a.1", "the id the page shows")
        expect.equal(tradeList(game.transactions, SELLER), { "a.1 applied" })
        expect.equal(tradeList(game.transactions, BUYER), { "a.1 applied" }, "the same id on both sides")

        -- The decision cannot be written: the second trade waits in both keys.
        for _ = 1, 8 do
            world.failNext("UpdateAsync", "a.2", "before")
        end
        game.trade(SELLER, BUYER, "sword-2", 30)
        world.advance(0.1)
        expect.equal(tradeList(game.transactions, SELLER), { "a.1 applied", "a.2 waiting, 1 step(s) here" })
    end)
end
