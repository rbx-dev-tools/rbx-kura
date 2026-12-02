local AuditTypes = require("./AuditTypes")
local SpecTypes = require("../../bench/spec/SpecTypes")
local buildEvent = require("./buildEvent")

return function(spec: SpecTypes.Spec)
    spec.test("an event says what moved, where, and who wrote it", function(expect)
        local applied: AuditTypes.Applied = {
            id = 1234567890,
            operation = "Coins.spend",
            slice = "coins",
            deltas = { coins = -100 },
            uniquesIn = { swords = { "sword-00f3" } },
            uniquesOut = {},
            record = "player/u1234567890",
            session = "job#3",
            counterpart = "world/wshop",
            origin = "game",
            balances = { coins = 400 },
        }
        local event = buildEvent(
            applied,
            { build = "318", server = "job", at = 1796054400, category = "Shop", once = "order-17" }
        )
        expect.equal(event, {
            operation = "Coins.spend",
            category = "Shop",
            id = 1234567890,
            record = "player/u1234567890",
            deltas = { coins = -100 },
            balances = { coins = 400 },
            uniquesIn = { swords = { "sword-00f3" } },
            uniquesOut = {},
            counterpart = "world/wshop",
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
            record = "world/wplot-17",
            session = "job#1",
            origin = "credit",
            balances = { coins = 5 },
        }
        local event = buildEvent(applied, { build = "1", server = "job", at = 0, category = nil, once = nil })
        applied.deltas.coins = 99
        applied.balances.coins = 99
        applied.uniquesIn.swords = { "late" }
        expect.equal(event.deltas, { coins = 5 })
        expect.equal(event.balances, { coins = 5 })
        expect.equal(event.uniquesIn, {})
    end)
end
