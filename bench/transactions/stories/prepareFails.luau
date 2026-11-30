local SimFormat = require("../../sim/SimFormat")
local TradeTypes = require("../TradeTypes")
local TransferFormat = require("../../transfers/TransferFormat")
local openMarket = require("../openMarket")

local scenario: TradeTypes.Scenario = {
    name = "prepareFails",
    summary = "The writes to the second participant fail, or land and raise, while the first "
        .. "participant is already prepared; most of the time the server then crashes. The "
        .. "commit must never be asked for on the strength of one prepare.",
    proves = { "T2", "E2" },
    patterns = { "CommitBeforeAllPrepared" },
    run = function(stage)
        local world, random = stage.world, stage.random
        local a, c = stage.node("A"), stage.node("C")
        local items = openMarket(stage, a, { 1001, 1002 }, 100)
        local item = items[1001]
        if item == nil then
            return
        end

        local heal = world.faults.add({
            kind = if random.chance(0.5) then "committedError" else "error",
            op = "UpdateAsync",
            server = "A",
            store = TransferFormat.PLAYER_STORE,
            key = "u1002",
        })
        stage.trade(a, 1001, 1002, item, random.integer(1, 100))
        if random.chance(0.7) then
            local after = random.range(0.2, 6)
            world.scheduler.spawn(SimFormat.DIRECTOR_OWNER, function()
                world.sleep(after)
                a.server.crash()
            end)
        end
        stage.sleep(random.range(8, 30))
        heal()
        stage.sleep(random.range(5, 40))
        for _, userId in { 1001, 1002 } do
            stage.leave(a, userId)
            stage.join(c, userId)
        end
        stage.sleep(120)
    end,
}

return scenario
