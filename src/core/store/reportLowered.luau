-- What becomes of a plain update that lowers an amount or drops a unique item (requirement
-- A3): value leaves through operations. With `strictUpdates` (Studio and tests) it raises, before
-- anything is kept; elsewhere it is applied, because refusing it in production would turn a missed
-- test into a broken game, and made visible each time: counted, an event of the log at the level
-- `warn` whether `debug` is on or not, and one warning per slice. `update`, the update steps of
-- `applyAll` (A19) and a `beforeSave` collector's value (`checkCollected`) all end here.
local SessionTypes = require("../session/SessionTypes")
local logEvent = require("../report/logEvent")

local function reportLowered(context: SessionTypes.Context, session: SessionTypes.Session, key: string, lowered: string)
    if context.strictUpdates then
        error(`an update of slice "{key}" lowers {lowered}: value leaves through an operation`, 0)
    end
    context.services.report.count("update.loweredTotal", 1)
    logEvent(context, "warn", "lowered", session, { outcome = "Applied" }, `slice={key} lowered {lowered}`)
    if not context.loweredWarned[key] then
        context.loweredWarned[key] = true
        context.services.report.warn(
            `an update of slice "{key}" lowered {lowered}: applied in production, but value must leave through an operation (A3)`
        )
    end
end

return reportLowered
