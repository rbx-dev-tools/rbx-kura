local SimFormat = require("../../sim/SimFormat")
local TradeFormat = require("../TradeFormat")
local TradeTypes = require("../TradeTypes")
local TransferFormat = require("../../transfers/TransferFormat")
local openMarket = require("../openMarket")

local scenario: TradeTypes.Scenario = {
    name = "frozenCoordinator",
    summary = "The coordinator freezes after its first or its second prepare, sometimes with its "
        .. "decision already on its way to the service and held there. Another server takes "
        .. "both records over and lifts them; the coordinator then wakes up and its decision "
        .. "lands. The trade is whole or absent, and what the coordinator reports is what the "
        .. "keys hold.",
    proves = { "T2", "A6", "P1" },
    patterns = { "ReportFromMarker", "LiftWithoutAbort" },
    run = function(stage)
        local world, random = stage.world, stage.random
        local a, c = stage.node("A"), stage.node("C")
        local items = openMarket(stage, a, { 1001, 1002 }, 100)
        local item = items[1001]
        if item == nil then
            return
        end

        -- A decision A sends stays in flight for minutes: it lands after everything else.
        world.faults.add({
            kind = "delay",
            op = "UpdateAsync",
            server = "A",
            store = TradeFormat.DECISION_STORE,
            seconds = random.range(60, 150),
        })
        -- The freeze comes with the first or the second write of A to the records, at once or a
        -- moment later: before the next call leaves, or just after.
        local step = random.integer(1, 2)
        local lag = if random.chance(0.5) then 0 else random.range(0.02, 0.7)
        local seen = 0
        stage.watchWrites("A", function(_: number, store: string)
            if store ~= TransferFormat.PLAYER_STORE then
                return
            end
            seen += 1
            if seen ~= step then
                return
            elseif lag == 0 then
                a.server.freeze()
            else
                world.scheduler.spawn(SimFormat.DIRECTOR_OWNER, function()
                    world.sleep(lag)
                    if a.server.status() == "running" then
                        a.server.freeze()
                    end
                end)
            end
        end)
        stage.trade(a, 1001, 1002, item, random.integer(1, 100))
        stage.sleep(random.range(2, 6))

        -- The players move on. One of them, or both.
        local movers = { { 1001, 1002 }, { 1001 }, { 1002 }, { 1001, 1002 } }
        for _, userId in movers[random.integer(1, #movers)] do
            stage.join(c, userId)
        end
        stage.sleep(random.range(60, 110))
        if a.server.status() == "frozen" then
            a.server.thaw()
        end
        stage.sleep(random.range(160, 200))
    end,
}

return scenario
