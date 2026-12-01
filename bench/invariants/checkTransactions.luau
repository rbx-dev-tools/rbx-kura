-- T6: nothing stays hanging. Once every player came back and the sweep ran (`restPass`), no record
-- is still prepared for a transaction and no decision key is left: an orphan is aborted by its
-- coordinator, resolved by the next server that loads the record, or cleared by the sweep.
--
-- What the rest pass resolves stays visible. The records prepared at rest are counted
-- (`preparedAtRest`), and a release that wrote a record still prepared for a transaction its own
-- server had already decided breaches T2: the release waits for the decision, so it had it to
-- apply, and nothing but a later load would ever resolve that record.
local InvariantTypes = require("./InvariantTypes")
local sortedKeys = require("../game/sortedKeys")

local checkTransactions: InvariantTypes.Check = function(facts, report)
    for _, user in sortedKeys(facts.settled.stored) do
        local pending = facts.settled.stored[user].pending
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
    for _, key in sortedKeys(facts.decisionsLeft) do
        table.insert(report.violations, {
            id = "T6",
            rule = "a decision key was left at rest, after every record came back and the sweep ran",
            t = facts.restAt,
            detail = key,
        })
    end

    for _, user in sortedKeys(facts.finalStored) do
        local pending = facts.finalStored[user].pending
        if pending ~= nil then
            report.metrics.preparedAtRest += 1
            local written = facts.commits[facts.adapter.keyOf(user)] or {}
            local last = written[#written]
            local decided = facts.decidedAt[pending]
            if
                facts.adapter.locksInKey
                and last ~= nil
                and last.holder == nil
                and decided ~= nil
                and decided.server == last.server
                and decided.seq < last.seq
            then
                table.insert(report.violations, {
                    id = "T2",
                    rule = "a release wrote the record still prepared for a transaction its server had decided",
                    t = last.t,
                    user = user,
                    detail = `{pending}, decided by {decided.server} before the release`,
                })
            end
        end
    end
end

return checkTransactions
