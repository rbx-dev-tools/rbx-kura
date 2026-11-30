local SpecTypes = require("../spec/SpecTypes")
local adapterFactories = require("../adapters/adapterFactories")
local asTable = require("../../src/libraries/asTable")
local checkSynthetic = require("../spec/checkSynthetic")
local countViolations = require("../spec/countViolations")
local createTemplate = require("../game/createTemplate")

-- A profile that gave `amount` coins as the gift `id`, with or without the gift in its outbox.
local function giver(id: string, amount: number, waiting: boolean): unknown
    local data = createTemplate()
    data.earned, data.coins = 1, 10 - amount
    data.sent[id] = amount
    local stored: { [unknown]: unknown } = asTable(data) or {}
    if waiting then
        stored.outbox = { [id] = true }
    end
    return stored
end

return function(spec: SpecTypes.Spec)
    local adapter = adapterFactories["naive-modules"]()

    local function sentGift(waiting: boolean, credited: number)
        return checkSynthetic(adapter, false, function(world)
            local store = world.addServer("A").getDataStore(adapter.store)
            world.history.record({
                kind = "gift",
                server = "A",
                user = 1001,
                other = 1002,
                id = "gift1",
                amount = 4,
                result = "sent",
            })
            store:SetAsync(adapter.keyOf(1001), giver("gift1", 4, waiting))
            local receiver = createTemplate()
            if credited > 0 then
                receiver.coins = credited
                receiver.received.gift1 = credited
            end
            store:SetAsync(adapter.keyOf(1002), receiver)
        end)
    end

    spec.test("a debit whose credit still waits in the outbox is in transit, not lost", function(expect)
        local report = sentGift(true, 0)
        expect.equal(report.violations, {})
        expect.equal(report.metrics.coinsInTransit, 4, "in transit")
        expect.equal(report.metrics.coinsDestroyed, 0, "destroyed")
    end)

    spec.test("a transfer the library took and that is nowhere at rest breaches T3", function(expect)
        local report = sentGift(false, 0)
        expect.equal(countViolations(report, "T3", "value destroyed"), 1)
        expect.equal(report.metrics.coinsDestroyed, 4, "destroyed")
    end)

    spec.test("a transfer credited twice breaches T3", function(expect)
        local report = sentGift(false, 8)
        expect.equal(countViolations(report, "T3", "more than once"), 1)
        expect.equal(report.metrics.coinsDuplicated, 4, "duplicated")
    end)

    spec.test("a transaction reported abandoned that left its debit behind breaches T2", function(expect)
        local report = checkSynthetic(adapter, false, function(world)
            local store = world.addServer("A").getDataStore(adapter.store)
            world.history.record({ kind = "trade", server = "A", user = 1001, other = 1002, id = "trade1", amount = 4 })
            world.history.record({ kind = "tradeEnd", server = "A", user = 1001, id = "trade1", result = "abandoned" })
            store:SetAsync(adapter.keyOf(1001), giver("trade1", 4, false))
        end)
        expect.equal(countViolations(report, "T2", "abandoned"), 1)
    end)
end
