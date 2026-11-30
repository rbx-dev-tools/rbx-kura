-- E7: a record does not grow until it breaks. The data store refuses a value over 4 MB and a
-- string that is not valid UTF-8; a library that sends one has let the record reach a state it
-- cannot save any more. The refusal must come when the slice is changed, not at the save: every
-- value of the profile store that the data store refused is a breach.
local InvariantTypes = require("./InvariantTypes")

local checkStoreRefusals: InvariantTypes.Check = function(facts, report)
    for _, event in facts.events do
        if event.kind == "storeRefused" and event.store == facts.adapter.store and event.key then
            table.insert(report.violations, {
                id = "E7",
                rule = "the data store refused a value of the profile store",
                t = event.t,
                server = event.server,
                user = facts.adapter.userOf(event.key),
                detail = `{event.id or "a write"} of {event.key}`,
            })
        end
    end
end

return checkStoreRefusals
