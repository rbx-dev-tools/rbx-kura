local TradeFormat = require("../TradeFormat")
local TradeTypes = require("../TradeTypes")
local openMarket = require("../openMarket")

-- What fails in the store of the decisions: every call, only the removals, or the writes that
-- land and then raise.
local OUTAGES: { { op: string?, kind: "error" | "committedError" } } = {
    { op = nil, kind = "error" },
    { op = "RemoveAsync", kind = "error" },
    { op = "UpdateAsync", kind = "committedError" },
    { op = "GetAsync", kind = "error" },
}

local scenario: TradeTypes.Scenario = {
    name = "decisionStoreDown",
    summary = "The built-in decision store, a data store of the instance beside the records, "
        .. "fails while trades run: every call, the removals, the reads, or the writes that land "
        .. "and raise, from seconds to past the abort timeout, while the stores of the records "
        .. "work. Trades go on after it comes back, the players change server, and every key "
        .. "left behind is swept.",
    proves = { "T2", "E2", "T6" },
    patterns = {},
    run = function(stage)
        local world, random = stage.world, stage.random
        local a, c = stage.node("A"), stage.node("C")
        local users = { 1001, 1002, 1003, 1004 }
        local items = openMarket(stage, a, users, 200)

        local outage = OUTAGES[random.integer(1, #OUTAGES)]
        local heal = world.faults.add({
            kind = outage.kind,
            op = outage.op,
            server = "A",
            store = TradeFormat.DECISION_STORE,
            chance = random.range(0.5, 1),
        })
        local healAfter = random.range(5, 90)
        local elapsed = 0
        local healed = false
        -- Trades between the pairs, the seller of each giving the item it was given.
        for round = 1, 6 do
            local seller = users[(round - 1) % #users + 1]
            local buyer = users[round % #users + 1]
            local item = items[seller]
            if item ~= nil then
                local trade = stage.trade(a, seller, buyer, item, random.integer(1, 50))
                local wait = random.range(2, 20)
                stage.sleep(wait)
                elapsed += wait
                if trade ~= nil and trade.pending.status() == "done" then
                    items[seller], items[buyer] = nil, item
                end
            else
                stage.sleep(2)
                elapsed += 2
            end
            if not healed and elapsed >= healAfter then
                heal()
                healed = true
            end
        end
        if not healed then
            heal()
        end
        stage.sleep(random.range(5, 30))
        for _, userId in users do
            stage.leave(a, userId)
            stage.join(c, userId)
        end
        stage.sleep(120)
    end,
}

return scenario
