local AuditTypes = require("./AuditTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local buildEvent = require("./buildEvent")

return function(spec: SpecTypes.Spec)
    spec.test("an event says what moved, where, and who wrote it", function(expect)
        local applied: AuditTypes.Applied = {
            id = 1234567890,
            operation = "Coins.spend",
            category = "Shop",
            slice = "coins",
            deltas = { coins = -100 },
            uniquesIn = { "sword-00f3" },
            uniquesOut = {},
            once = "order-17",
        }
        local event = buildEvent(applied, {
            record = "mygame.player.test.v1/u1234567890",
            session = "job#3",
            balances = { coins = 400 },
            counterpart = "mygame.world.test.v1/wshop",
            build = "318",
            server = "job",
            at = 1796054400,
        })
        expect.equal(event, {
            operation = "Coins.spend",
            category = "Shop",
            id = 1234567890,
            record = "mygame.player.test.v1/u1234567890",
            deltas = { coins = -100 },
            balances = { coins = 400 },
            uniquesIn = { "sword-00f3" },
            uniquesOut = {},
            counterpart = "mygame.world.test.v1/wshop",
            once = "order-17",
            session = "job#3",
            build = "318",
            server = "job",
            at = 1796054400,
        })
    end)

    spec.test("an event shares no table with what it was built from", function(expect)
        local applied: AuditTypes.Applied = {
            id = "plot-17",
            operation = "Chest.deposit",
            slice = "chest",
            deltas = { coins = 5 },
            uniquesIn = {},
            uniquesOut = {},
        }
        local balances = { coins = 5 }
        local event = buildEvent(applied, { record = "r", balances = balances, build = "1", server = "job", at = 0 })
        applied.deltas.coins = 99
        balances.coins = 99
        table.insert(applied.uniquesIn, "late")
        expect.equal(event.deltas, { coins = 5 })
        expect.equal(event.balances, { coins = 5 })
        expect.equal(event.uniquesIn, {})
        expect.equal(event.session, nil)
        expect.equal(event.counterpart, nil)
    end)
end
