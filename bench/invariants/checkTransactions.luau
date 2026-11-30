-- T6: nothing stays hanging. At rest, no record is still prepared for a transaction that nobody
-- decided: an orphan is aborted by its coordinator, resolved by the next server that loads the
-- record, or cleared by the sweep.
local InvariantTypes = require("./InvariantTypes")
local sortedKeys = require("../game/sortedKeys")

local checkTransactions: InvariantTypes.Check = function(facts, report)
    for _, user in sortedKeys(facts.finalStored) do
        local pending = facts.finalStored[user].pending
        if pending ~= nil then
            table.insert(report.violations, {
                id = "T6",
                rule = "a record was left prepared for a transaction that nobody resolved",
                t = facts.restAt,
                user = user,
                detail = pending,
            })
        end
    end
end

return checkTransactions
