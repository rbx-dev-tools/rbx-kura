-- Every record of a player, for a data-access request (requirement X5, design 32.8): the
-- profile, the one record of a player, in the stored form of its slices (`exportRecord`). Read
-- only: nothing is taken, asked or written, so an admin command may run it while the player plays
-- on any server. Yields, unless the profile is held here.
--
-- Refused as a whole only when the server is closing, or when the declarations cannot work
-- together (`sealOrRefuse`, as for the first view); a profile that cannot be read is in the
-- export with its reason.
local KuraTypes = require("../../KuraTypes")
local SessionTypes = require("../session/SessionTypes")
local ToolTypes = require("./ToolTypes")
local exportRecord = require("./exportRecord")
local sealOrRefuse = require("../session/sealOrRefuse")
local subjectOf = require("../naming/subjectOf")

local function exportPlayer(context: SessionTypes.Context, userId: number): KuraTypes.Result<ToolTypes.PlayerExport>
    local subject = if type(userId) == "number" then subjectOf(userId) else nil
    if subject == nil or subject.kind ~= "player" then
        error(`exportAsync: {tostring(userId)} is not the user id of a player`, 0)
    end
    if context.closing then
        return { ok = false, reason = "Closing" }
    elseif sealOrRefuse(context, `the first export, of {userId}`) then
        return {
            ok = false,
            reason = "MigrationFailed",
            detail = "the declarations of the slices cannot work together",
        }
    end
    local profile = exportRecord(context, userId, "player")
    context.services.report.count("records.exported", 1)
    return { ok = true, value = { userId = userId, records = { profile } } }
end

return exportPlayer
