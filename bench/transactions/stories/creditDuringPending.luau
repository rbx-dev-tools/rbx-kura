local TradeTypes = require("../TradeTypes")
local TransferFormat = require("../../transfers/TransferFormat")
local openMarket = require("../openMarket")

local scenario: TradeTypes.Scenario = {
    name = "creditDuringPending",
    summary = "While a trade is between its prepares and its decision, held there by a slow "
        .. "write, a gift from a third player and coins earned are credited to a slice the "
        .. "trade reserves. The trade then commits. Neither credit may be lost under the future "
        .. "state.",
    proves = { "T2", "T1" },
    patterns = { "MergeDuringPending" },
    run = function(stage)
        local world, random = stage.world, stage.random
        local a, c = stage.node("A"), stage.node("C")
        local items = openMarket(stage, a, { 1001, 1002, 1003 }, 100)
        local item = items[1001]
        if item == nil then
            return
        end

        -- The first write of the trade to the seller takes its time: the window stays open.
        world.faults.add({
            kind = "delay",
            op = "UpdateAsync",
            server = "A",
            store = TransferFormat.PLAYER_STORE,
            key = "u1001",
            seconds = random.range(1, 5),
            count = 1,
        })
        local before = random.chance(0.5)
        if before then
            stage.gift(a, 1003, 1002, random.integer(1, 40))
        end
        stage.trade(a, 1001, 1002, item, random.integer(1, 60))
        if not before then
            stage.gift(a, 1003, 1002, random.integer(1, 40))
        end
        stage.sleep(random.range(0.1, 1.5))
        stage.mint(a, 1002, random.integer(1, 30))
        stage.mint(a, 1001, random.integer(1, 30))
        stage.sleep(random.range(20, 40))
        for _, userId in { 1001, 1002, 1003 } do
            stage.leave(a, userId)
            stage.join(c, userId)
        end
        stage.sleep(90)
    end,
}

return scenario
