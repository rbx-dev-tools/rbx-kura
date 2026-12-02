-- Reports a value of a `beforeSave` collector that was not kept (requirement A27): the slice stays
-- as it was and the save goes on. Counted (`collect.refused`), warned of unless the failure was
-- already reported with its stack (a collector that raised or yielded), told to the game through
-- the signal `beforeSaveRefused` (id, slice, reason) and written as an event of the log at the
-- level `warn`, whether `debug` is on or not.
local KuraTypes = require("../../KuraTypes")
local SessionTypes = require("./SessionTypes")
local logEvent = require("../report/logEvent")

local function refuseCollected(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    key: string,
    reason: KuraTypes.Reason,
    detail: string?
)
    local report = context.services.report
    report.count("collect.refused", 1)
    if reason ~= "Raised" and reason ~= "Yielded" then
        report.warn(`beforeSave of slice "{key}" refused ({reason}): {detail or ""}`)
    end
    logEvent(context, "warn", "collect", session, { outcome = reason }, `slice={key} {detail or ""}`)
    context.signals.beforeSaveRefused.fire(session.id, key, reason)
end

return refuseCollected
