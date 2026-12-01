local TradeTypes = require("../TradeTypes")
local TransferFormat = require("../../transfers/TransferFormat")
local openMarket = require("../openMarket")

local scenario: TradeTypes.Scenario = {
    name = "latePrepare",
    summary = "The writes that prepare a participant are held on their way for a minute or two. "
        .. "Meanwhile another server takes that record, and its player trades and earns there. "
        .. "The prepares then land, long after everything about the trade was settled: they must "
        .. "change nothing.",
    proves = { "T2", "E2", "P1" },
    patterns = { "PrepareIgnoresOutcome" },
    run = function(stage)
        local world, random = stage.world, stage.random
        local a, c = stage.node("A"), stage.node("C")
        local items = openMarket(stage, a, { 1001, 1002 }, 100)
        local item = items[1001]
        if item == nil then
            return
        end
        stage.join(c, 1003)
        stage.joined(c, 1003, 30)
        stage.mint(c, 1003, 100)

        -- Every write of A to the record of one participant from now on, most often the second
        -- one: the core gives a call up after its time limit and a save is then sent again, so
        -- one slow write alone would be followed by a fast one that lands.
        local late = if random.chance(0.75) then 1002 else 1001
        world.faults.add({
            kind = "delay",
            op = "UpdateAsync",
            server = "A",
            store = TransferFormat.PLAYER_STORE,
            key = `u{late}`,
            seconds = random.range(45, 130),
        })
        stage.trade(a, 1001, 1002, item, random.integer(1, 100))
        stage.sleep(random.range(1, 5))

        -- That player is taken by another server, and goes on playing there.
        stage.join(c, late)
        if stage.joined(c, late, 60) then
            stage.mint(c, late, random.integer(1, 20))
            local other = stage.mintItem(c, late)
            stage.sleep(random.range(11, 14))
            if other ~= nil then
                stage.trade(c, late, 1003, other, random.integer(1, 50))
            end
        end
        stage.sleep(random.range(120, 160))
        local remaining = if late == 1002 then 1001 else 1002
        stage.leave(a, remaining)
        stage.join(c, remaining)
        stage.sleep(60)
    end,
}

return scenario
