local TradeFormat = require("../TradeFormat")
local TradeTypes = require("../TradeTypes")
local openMarket = require("../openMarket")

local scenario: TradeTypes.Scenario = {
    name = "orphanSweep",
    summary = "Three trades run on one server, which crashes at the write the seed picks, and "
        .. "nobody comes back. The sweep is then given the decision keys that are left: it "
        .. "resolves their records through short sessions, and no decision key and no decided "
        .. "transaction stays hanging.",
    proves = { "T6", "T2" },
    patterns = { "RemoveBeforeAcks" },
    run = function(stage)
        local world, random = stage.world, stage.random
        local a = stage.node("A")
        local users = { 1001, 1002, 1003, 1004, 1005, 1006 }
        local items = openMarket(stage, a, users, 100)

        local step = random.integer(1, 16)
        stage.watchWrites("A", function(count: number)
            if count == step then
                a.server.crash()
            end
        end)
        for pair = 0, 2 do
            local seller, buyer = 1001 + 2 * pair, 1002 + 2 * pair
            local item = items[seller]
            if item ~= nil then
                stage.trade(a, seller, buyer, item, random.integer(1, 100))
            end
            if random.chance(0.5) then
                stage.sleep(random.range(0.05, 1))
            end
        end
        stage.sleep(random.range(5, 20))
        a.server.crash()
        stage.sleep(random.range(60, 600))

        local sweeper = stage.node("S")
        local swept = false
        sweeper.server.spawn(function()
            sweeper.sweep(world.backend.keys(TradeFormat.DECISION_STORE))
            swept = true
        end)
        local waited = 0
        while not swept and waited < 900 do
            stage.sleep(5)
            waited += 5
        end
        stage.sleep(5)
        stage.expect(swept, "T6", "the sweep did not end", "after 900 seconds")
        local left = world.backend.keys(TradeFormat.DECISION_STORE)
        stage.expect(#left == 0, "T6", "a decision key is left after the sweep", table.concat(left, ", "))
        sweeper.server.crash()
    end,
}

return scenario
