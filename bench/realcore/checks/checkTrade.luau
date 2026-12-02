-- `trade`: a trade between two keys one server holds, decided in the built-in decision store of
-- the transactions module (requirement T2, design 11.4). With nothing injected it must be done;
-- both keys must hold it after it, the player record its coins less the price and the world
-- record the price; and the decision key must be gone from the store the library named. What the
-- keys hold is also judged with every scenario (`checkRecords`, `checkOwners`).
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")
local checkScripts = require("./checkScripts")
local numberOf = require("./numberOf")
local pickEvents = require("./pickEvents")
local textOf = require("./textOf")

local SCENARIO = "trade"

local function coinsAfter(events: { CoreRunTypes.Event }, record: string): number?
    for _, snapshot in pickEvents(events, SCENARIO, CoreRunFormat.TRADE_ROLE, "snapshot", record) do
        if snapshot.fields.label == "after" then
            return numberOf(snapshot.fields, "coins")
        end
    end
    return nil
end

local function checkTrade(events: { CoreRunTypes.Event }, findings: CoreRunTypes.Findings)
    local complete = checkScripts(events, SCENARIO, { CoreRunFormat.TRADE_ROLE }, findings)
    local traded = pickEvents(events, SCENARIO, CoreRunFormat.TRADE_ROLE, "trade", nil)[1]
    if traded == nil then
        if complete then
            findings.fail("the trade never settled")
        end
        return
    end
    local fields = traded.fields
    findings.measure("tradeSeconds", numberOf(fields, "seconds") or 0)
    if fields.status ~= "done" then
        findings.fail(
            `the trade settled as {textOf(fields, "status")} ({textOf(fields, "reason")}), expected done: nothing was injected`
        )
        return
    end

    local decision = pickEvents(events, SCENARIO, CoreRunFormat.TRADE_ROLE, "decision", nil)[1]
    if decision == nil then
        findings.fail("the decision key was never looked at")
    else
        findings.measure("decisionRemovedSeconds", numberOf(decision.fields, "seconds") or 0)
        if decision.fields.removed ~= true then
            findings.fail(
                `the built-in store still held the decision key {CoreRunFormat.DECISION_WAIT_SECONDS} s after the trade`
            )
        end
    end

    local paid, earned = coinsAfter(events, "player"), coinsAfter(events, "world")
    local expectPaid = CoreRunFormat.TRADE_COINS - CoreRunFormat.TRADE_PRICE
    if paid ~= expectPaid or earned ~= CoreRunFormat.TRADE_PRICE then
        findings.fail(
            `after the trade the keys held {tostring(paid)} and {tostring(earned)} coins, expected {expectPaid} `
                .. `in the player record and {CoreRunFormat.TRADE_PRICE} in the world record`
        )
    end
end

return checkTrade
