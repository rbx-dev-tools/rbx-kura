-- Tells that a load finished a creation or a deletion an earlier session left under way
-- (requirement N8): a repair, never the daily path, so it must not happen unseen. Counted
-- (`records.repaired`) and written as an event of the log at the level `info`, whether `debug` is
-- on or not, about the profile or the world whose list it repaired: the record repaired, and what
-- became of it (`Ready`, the record exists; `Dropped`, the entry left, no record behind it;
-- `Deleted`, the deletion was finished).
local KuraTypes = require("../../KuraTypes")
local RecordsTypes = require("./RecordsTypes")
local SessionTypes = require("../session/SessionTypes")
local logEvent = require("../report/logEvent")

local function announceRepair(
    context: SessionTypes.Context,
    owner: SessionTypes.Session,
    id: KuraTypes.Id,
    outcome: RecordsTypes.RepairOutcome
)
    context.services.report.count("records.repaired", 1)
    logEvent(context, "info", "repair", owner, { outcome = outcome }, `repaired={tostring(id)}`)
end

return announceRepair
