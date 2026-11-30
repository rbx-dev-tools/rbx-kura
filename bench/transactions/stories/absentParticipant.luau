local TradeFormat = require("../TradeFormat")
local TradeTypes = require("../TradeTypes")
local openMarket = require("../openMarket")
local readDecision = require("../../../src/modules/transactions/readDecision")
local readTrades = require("../readTrades")

local scenario: TradeTypes.Scenario = {
    name = "absentParticipant",
    summary = "The coordinator crashes at the write the seed picks, from its first prepare to the "
        .. "removal of its decision key. One participant comes back at once on another server; "
        .. "the other stays away for hours. Whatever the first one became, the second becomes "
        .. "the same, and a commit decision is still there when it comes.",
    proves = { "T2", "T6" },
    patterns = { "RemoveBeforeAcks", "CommitBeforeAllPrepared" },
    run = function(stage)
        local world, random = stage.world, stage.random
        local a, c, d = stage.node("A"), stage.node("C"), stage.node("D")
        local items = openMarket(stage, a, { 1001, 1002 }, 100)
        local item = items[1001]
        if item == nil then
            return
        end

        local step = random.integer(1, 6)
        stage.watchWrites("A", function(count: number)
            if count == step then
                a.server.crash()
            end
        end)
        local trade = stage.trade(a, 1001, 1002, item, random.integer(1, 100))
        stage.sleep(random.range(3, 10))
        a.server.crash()

        local first = random.integer(1001, 1002)
        local second = if first == 1001 then 1002 else 1001
        stage.join(c, first)
        stage.joined(c, first, 80)
        stage.sleep(random.range(15, 40))

        -- A record that still holds the future state of a trade the other record applied must
        -- find the commit decision in its key: the marker outlives every prepared participant.
        if trade ~= nil then
            local applied, waiting = false, false
            for _, one in readTrades(world, {}) do
                local recorded = one.zone.resolved[trade.pending.id]
                applied = applied or (recorded ~= nil and recorded.outcome == "applied")
                waiting = waiting or (one.zone.pending ~= nil and one.zone.pending.id == trade.pending.id)
            end
            if applied and waiting then
                local decision = readDecision((world.backend.read(TradeFormat.DECISION_STORE, trade.pending.id)))
                stage.expect(
                    decision ~= nil and decision.state == "committed",
                    "T2",
                    "a commit decision was removed while a participant still held its future state",
                    trade.pending.id
                )
            end
        end

        stage.sleep(random.range(3600, 40000))
        stage.join(d, second)
        stage.joined(d, second, 80)
        stage.sleep(30)
    end,
}

return scenario
