-- Tells the developer why a load was refused as "MissingField" (requirement A2), with the two
-- fixes: a `LoadFailed` problem at each refusal (X8, one `[kura]` line), and in Studio and the
-- test world the same text raised once per instance, in a thread of its own so the load still
-- answers. A live server only warns.
local SessionTypes = require("./SessionTypes")
local SliceFormat = require("../slices/SliceFormat")
local reportProblem = require("../report/reportProblem")

local function reportMissingField(context: SessionTypes.Context, session: SessionTypes.Session, detail: string)
    local refused = `the load is refused (MissingField): {detail}. {SliceFormat.MISSING_FIELD_FIXES}`
    reportProblem(context, "LoadFailed", session.id, refused, nil, nil)
    local text = `the load of {session.name.key} is refused (MissingField): {detail}. {SliceFormat.MISSING_FIELD_FIXES}`
    if context.environment ~= "live" and not context.missingFieldRaised then
        context.missingFieldRaised = true
        context.services.tasks.spawn(function()
            error(text, 0)
        end)
    end
end

return reportMissingField
