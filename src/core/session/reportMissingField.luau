-- Tells the developer why a load was refused as "MissingField" (requirement A2), with the two
-- fixes: a warning at each refusal, and in Studio and the test world the same text raised once per
-- instance, in a thread of its own so the load still answers. A live server only warns.
local SessionTypes = require("./SessionTypes")
local SliceFormat = require("../slices/SliceFormat")

local function reportMissingField(context: SessionTypes.Context, key: string, detail: string)
    local text = `the load of {key} is refused (MissingField): {detail}. {SliceFormat.MISSING_FIELD_FIXES}`
    context.services.report.warn(text)
    if context.environment ~= "live" and not context.missingFieldRaised then
        context.missingFieldRaised = true
        context.services.tasks.spawn(function()
            error(text, 0)
        end)
    end
end

return reportMissingField
