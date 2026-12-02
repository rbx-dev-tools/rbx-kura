local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local asTable = require("../../../../src/libraries/asTable")
local giveCoinsOrder = require("./giveCoinsOrder")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("an order waits in the record of an offline player and is applied once at the load", function(expect)
        local world = Testing.createMemoryWorld()
        local function start(job: string)
            local store = Kura.createStore({ services = world.server(job), storeName = "mygame" })
            local coins = store.slice<<{ balance: number }>>({ key = "coins", default = { balance = 0 } })
            return store, coins, giveCoinsOrder(store, coins)
        end
        local game, coins, _ = start("game")
        local _, _, tool = start("tool")
        expect.equal(tool.compensate(USER, "ticket-4521"), { ok = true })
        expect.equal(
            tool.compensate(USER, "ticket-4521"),
            { ok = false, reason = "Duplicate", detail = "AlreadyThere" },
            "a retry with the same id"
        )
        local function meta(): { [unknown]: unknown }
            local record: { [unknown]: unknown } = asTable(world.stored("mygame", "u1234567890")) or {}
            return asTable(record.meta) or {}
        end
        local waiting: { [unknown]: unknown } = asTable(meta().orders) or {}
        expect.truthy(waiting["ticket-4521"] ~= nil, "the order waits in meta.orders")
        expect.truthy(game.loadAsync(USER).ok)
        expect.equal(game.read(USER, coins), { balance = 100 })
        game.saveAsync(USER)
        expect.equal(meta().orders, nil)
        expect.equal(meta().ordersDone, { ["ticket-4521"] = 1 }, "the page's stored excerpt")
        expect.equal(world.failures, {})
    end)
end
