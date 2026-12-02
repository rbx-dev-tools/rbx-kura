-- Tells that the load of a session cleared its record under `freshOnJoin` (requirement A34,
-- design 35.4): every slice starts from its default and what the key held is gone, so it must never
-- happen unseen. Counted (`load.cleared`) and written as an event of the log at the level `info`,
-- whether `debug` is on or not; `info(id).cleared` answers it for the session.
local SessionTypes = require("./SessionTypes")
local logEvent = require("../report/logEvent")

local function announceCleared(context: SessionTypes.Context, session: SessionTypes.Session)
    context.services.report.count("load.cleared", 1)
    logEvent(context, "info", "fresh", session, { outcome = "Cleared" }, "freshOnJoin cleared the record")
end

return announceCleared
