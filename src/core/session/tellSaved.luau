-- Tells every plug-in that a write 2 ended (design 11.1): its outcome, the zones its last
-- transform saw in the key, and the snapshot it carried. A plug-in that throws stops neither the
-- others nor the save: its error goes to the report.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("./SessionTypes")
local safeRun = require("../../libraries/safeRun")

local function tellSaved(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    outcome: SessionTypes.SaveOutcome,
    seen: { [string]: unknown },
    save: PlayerDataTypes.SaveContext
)
    for _, plugin in table.clone(context.plugins) do
        local afterSave = plugin.afterSave
        if afterSave ~= nil then
            local failure = safeRun(function()
                afterSave(session.handle, outcome, seen, save)
            end)
            if failure ~= nil then
                context.raise(`afterSave of the plug-in "{plugin.name}": {failure.traceback}`)
            end
        end
    end
end

return tellSaved
