local AuditTypes = require("./AuditTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local mapEconomyEvents = require("./mapEconomyEvents")

local function eventOf(
    deltas: { [string]: number },
    balances: { [string]: number }?,
    category: string?
): AuditTypes.OperationEvent
    return {
        operation = "Shop.buySword",
        category = category,
        id = 1234567890,
        record = "mygame.player.test.v1/u1234567890",
        deltas = deltas,
        balances = balances,
        uniquesIn = {},
        uniquesOut = {},
        build = "318",
        server = "job",
        at = 1796054400,
    }
end

return function(spec: SpecTypes.Spec)
    spec.test("a total that rose is a source, one that fell is a sink", function(expect)
        local calls, skipped =
            mapEconomyEvents(eventOf({ coins = -100, gems = 5 }, { coins = 400, gems = 12 }, "Shop"), {})
        expect.equal(skipped, 0)
        expect.equal(calls, {
            {
                userId = 1234567890,
                flow = "Sink",
                currency = "coins",
                amount = 100,
                endingBalance = 400,
                transactionType = "Shop",
            },
            {
                userId = 1234567890,
                flow = "Source",
                currency = "gems",
                amount = 5,
                endingBalance = 12,
                transactionType = "Shop",
            },
        })
    end)

    spec.test("an operation with no category is gameplay", function(expect)
        local calls = mapEconomyEvents(eventOf({ coins = 25 }, { coins = 25 }), {})
        expect.equal(calls[1].transactionType, "Gameplay")
    end)

    spec.test("only the listed totals are logged, under their currency names", function(expect)
        local event = eventOf({ coins = 25, items = 1 }, { coins = 25, items = 3 })
        local calls, skipped = mapEconomyEvents(event, { currencies = { coins = "Gold" } })
        expect.equal(#calls, 1)
        expect.equal(calls[1].currency, "Gold")
        expect.equal(skipped, 0)
    end)

    spec.test("a total that did not move is not logged", function(expect)
        local calls = mapEconomyEvents(eventOf({ coins = 0 }, { coins = 10 }), {})
        expect.equal(calls, {})
    end)

    spec.test("a total with no balance is skipped and counted", function(expect)
        local calls, skipped = mapEconomyEvents(eventOf({ coins = 5, gems = 1 }, { gems = 1 }), {})
        expect.equal(#calls, 1)
        expect.equal(calls[1].currency, "gems")
        expect.equal(skipped, 1)
        local none, all = mapEconomyEvents(eventOf({ coins = 5 }), {})
        expect.equal(none, {})
        expect.equal(all, 1)
    end)

    spec.test("a balance is never logged below zero", function(expect)
        local calls = mapEconomyEvents(eventOf({ coins = -5 }, { coins = -1 }), {})
        expect.equal(calls[1].endingBalance, 0)
    end)

    spec.test("an event about a record that is not a player's logs nothing", function(expect)
        local event = eventOf({ coins = 5 }, { coins = 5 })
        event.id = "plot-17"
        local calls, skipped = mapEconomyEvents(event, {})
        expect.equal(calls, {})
        expect.equal(skipped, 0)
    end)

    spec.test("the game names the SKU", function(expect)
        local calls = mapEconomyEvents(eventOf({ coins = -100 }, { coins = 0 }, "Shop"), {
            skuOf = function(event: AuditTypes.OperationEvent): string?
                return event.operation
            end,
        })
        expect.equal(calls[1].itemSku, "Shop.buySword")
    end)
end
