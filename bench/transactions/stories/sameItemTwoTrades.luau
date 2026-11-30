local TradeTypes = require("../TradeTypes")
local TransferFormat = require("../../transfers/TransferFormat")
local openMarket = require("../openMarket")

local scenario: TradeTypes.Scenario = {
    name = "sameItemTwoTrades",
    summary = "One seller trades the same sword with two buyers, at once or a moment apart, with "
        .. "writes that fail or land and raise, and sometimes a crash. The sword ends in one bag "
        .. "and is paid for once.",
    proves = { "T2", "I1", "E2" },
    patterns = {},
    run = function(stage)
        local world, random = stage.world, stage.random
        local a, c = stage.node("A"), stage.node("C")
        local items = openMarket(stage, a, { 1001, 1002, 1003 }, 100)
        local sword = items[1001]
        if sword == nil then
            return
        end

        if random.chance(0.5) then
            world.faults.add({
                kind = if random.chance(0.5) then "committedError" else "error",
                op = "UpdateAsync",
                server = "A",
                store = TransferFormat.PLAYER_STORE,
                key = `u{random.integer(1001, 1003)}`,
                count = random.integer(1, 2),
            })
        end
        if random.chance(0.4) then
            local step = random.integer(1, 8)
            stage.watchWrites("A", function(count: number)
                if count == step then
                    a.server.crash()
                end
            end)
        end

        stage.trade(a, 1001, 1002, sword, random.integer(1, 100))
        local gaps = { 0, 0, random.range(0.02, 0.5), random.range(1, 4) }
        local gap = gaps[random.integer(1, #gaps)]
        if gap > 0 then
            stage.sleep(gap)
        end
        stage.trade(a, 1001, 1003, sword, random.integer(1, 100))
        -- Asked a third time once the first two had time to end.
        stage.sleep(random.range(3, 8))
        stage.trade(a, 1001, 1003, sword, random.integer(1, 100))

        stage.sleep(random.range(20, 60))
        for _, userId in { 1001, 1002, 1003 } do
            stage.leave(a, userId)
            stage.join(c, userId)
        end
        stage.sleep(120)
    end,
}

return scenario
