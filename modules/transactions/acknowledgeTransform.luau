-- Marks participants as resolved in the decision key of their transaction (design 11.4, step 5).
-- Pure. Returns the value to write, or nil when the key holds no decision (there is nothing to
-- acknowledge), and whether every participant is then acknowledged: only then may the key be
-- removed (broken/Transfer_RemoveBeforeAcks).
local TransactionTypes = require("./TransactionTypes")
local readDecision = require("./readDecision")

local function acknowledgeTransform(stored: unknown, records: { string }): (TransactionTypes.Decision?, boolean)
    local decision = readDecision(stored)
    if decision == nil then
        return nil, false
    end
    for _, record in records do
        if table.find(decision.participants, record) ~= nil then
            decision.acknowledged[record] = true
        end
    end
    local complete = true
    for _, record in decision.participants do
        complete = complete and decision.acknowledged[record] == true
    end
    return decision, complete
end

return acknowledgeTransform
