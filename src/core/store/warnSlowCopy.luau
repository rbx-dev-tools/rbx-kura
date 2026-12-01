-- The Studio warning of the writing mode `copy` (requirement A10, design 19.2): a copy-mode run
-- that took more than `ControlFormat.COPY_WARN_SECONDS`, copy and restoration included, warns once
-- per slice, naming the slice and the mode that would cost less on it.
local ControlFormat = require("../control/ControlFormat")
local SessionTypes = require("../session/SessionTypes")

local function warnSlowCopy(context: SessionTypes.Context, key: string, seconds: number?)
    if
        seconds == nil
        or context.environment ~= "studio"
        or seconds <= ControlFormat.COPY_WARN_SECONDS
        or context.slowCopyWarned[key]
    then
        return
    end
    context.slowCopyWarned[key] = true
    context.services.report.warn(
        `a write of slice "{key}" took {string.format("%.2f", seconds * 1000)} ms in copy mode: `
            .. `declare it with writes = "clone" and clone along the path each operation changes (A10)`
    )
end

return warnSlowCopy
