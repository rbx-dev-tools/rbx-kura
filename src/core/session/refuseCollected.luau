-- Reports a value of a `beforeSave` collector that was not kept (requirement A27): the slice stays
-- as it was and the save goes on. Counted (`collect.refused`), a `CollectRefused` problem (X8)
-- whose line is printed unless the failure was already reported with its stack (a collector that
-- raised or yielded), told to the game through the signal `beforeSaveRefused` (id, slice, reason)
-- and written as an event of the log at the level `warn`, whether `debug` is on or not.
local KuraTypes = require("../../KuraTypes")
local SessionTypes = require("./SessionTypes")
local logEvent = require("../report/logEvent")
local reportProblem = require("../report/reportProblem")

local function refuseCollected(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    key: string,
    reason: KuraTypes.Reason,
    detail: string?
)
    context.services.report.count("collect.refused", 1)
    -- A collector that raised or yielded was reported with its stack already: no second line.
    reportProblem(
        context,
        "CollectRefused",
        session.id,
        `beforeSave of slice "{key}" refused ({reason}): {detail or ""}`,
        nil,
        reason == "Raised" or reason == "Yielded"
    )
    logEvent(context, "warn", "collect", session, { outcome = reason }, `slice={key} {detail or ""}`)
    context.signals.beforeSaveRefused.fire(session.id, key, reason)
end

return refuseCollected
