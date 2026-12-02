-- Sets every slice of a held record back to what a new record of its kind starts with (A28,
-- design 31.9): the `studio` value in Studio when the slice gives one, else its default. All or
-- nothing: a slice a plug-in reserves (a transaction being decided) refuses the reset with its
-- reason, before anything changes. The zones are kept: the purchase ids, the markers, what is on
-- its way, so a reset never grants a purchase twice nor loses a transfer. Each slice that
-- changed fires `changed`, with no operation, and is logged for the replay check
-- (`replaceSlices`). Never yields.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("../session/SessionTypes")
local deepCopy = require("../../libraries/deepCopy")
local replaceSlices = require("./replaceSlices")

local function resetSession(context: SessionTypes.Context, session: SessionTypes.Session): PlayerDataTypes.Reason?
    local isStudio = context.services.server.isStudio
    local refused: PlayerDataTypes.Reason? = replaceSlices(context, session, function(key: string): unknown
        local entry = context.slices.slices[key]
        return deepCopy(if isStudio and entry.studio ~= nil then entry.studio else entry.default)
    end)
    if refused ~= nil then
        return refused
    end
    context.services.report.count("records.reset", 1)
    return nil
end

return resetSession
