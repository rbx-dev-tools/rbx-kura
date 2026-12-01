-- What becomes of a plain update that lowers a declared total or drops a unique item (requirement
-- A3): value leaves through operations. With `strictUpdates` (Studio and tests) it raises, before
-- anything is kept; elsewhere it is counted and warned of once per slice, and applied, because
-- refusing it in production would turn a missed test into a broken game. `update` and the update
-- steps of `applyAll` (A19) both end here.
local SessionTypes = require("../session/SessionTypes")

local function reportLowered(context: SessionTypes.Context, key: string, lowered: string)
    if context.strictUpdates then
        error(`an update of slice "{key}" lowers {lowered}: value leaves through an operation`, 0)
    end
    context.services.report.count("update.loweredTotal", 1)
    if not context.loweredWarned[key] then
        context.loweredWarned[key] = true
        context.services.report.warn(
            `an update of slice "{key}" lowered {lowered}: applied in production, but value must leave through an operation (A3)`
        )
    end
end

return reportLowered
