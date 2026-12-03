local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local asTable = require("../../../../src/libraries/asTable")
local hostOf = require("../../../../src/core/store/hostOf")
local tradeSmallest = require("./tradeSmallest")

local SELLER, BUYER = 1234567890, 1234567891

return function(spec: SpecTypes.Spec)
    spec.test("a sword for coins: both records change, or neither", function(expect)
        local world = Testing.createMemoryWorld()
        local store = Kura.createStore({ services = world.server("a"), storeName = "mygame" })
        local game = tradeSmallest(store)
        expect.truthy(store.loadAsync(SELLER).ok)
        expect.truthy(store.loadAsync(BUYER).ok)
        game.bag.update(SELLER, function()
            return { coins = 0, swords = { ["sword-1"] = true } }
        end)
        game.bag.update(BUYER, function()
            return { coins = 100, swords = {} }
        end)

        local refused = game.trade(SELLER, BUYER, "sword-9", 30)
        expect.equal(refused.status(), "failed")
        expect.equal(refused.result(), { ok = false, reason = "Refused", detail = "NotOwned" })

        local done = game.trade(SELLER, BUYER, "sword-1", 30)
        world.advance(5)
        expect.equal(done.status(), "done")
        expect.equal(done.result(), { ok = true })
        expect.equal(store.read(SELLER, game.bag), { coins = 30, swords = {} })
        expect.equal(store.read(BUYER, game.bag), { coins = 70, swords = { ["sword-1"] = true } })
        expect.equal(game.transactions.busy(BUYER), false)
        -- The decision key was written in the store the naming function gives, then removed.
        expect.equal(hostOf(store).storeName("decisions"), "mygame.decisions")
        expect.equal(world.counts["transactions.decisionRemovals"], 1)
        expect.equal(world.stored("mygame.decisions", done.id), nil)
        expect.equal(game.transactions.outcomeAsync(done.id, { SELLER, BUYER }), "applied")
        local record: { [unknown]: unknown } = asTable(world.stored("mygame", "u1234567890")) or {}
        local meta: { [unknown]: unknown } = asTable(record.meta) or {}
        local tx: { [unknown]: unknown } = asTable(meta.tx) or {}
        expect.equal(tx.count, 1, "the page's stored excerpt")
        expect.equal(tx.resolved, { [done.id] = { n = 1, outcome = "applied" } })
        expect.equal(world.failures, {})
    end)
end
