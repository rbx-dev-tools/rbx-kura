-- Every record of a player, for a data-access request (requirement X5, design 32.8): the profile,
-- then each slot and member record its index lists, in the order they were created, each in the
-- stored form of its slices (`exportRecord`). Read only: nothing is taken, asked or written, so an
-- admin command may run it while the player plays on any server. Yields, unless every record is
-- held here.
--
-- Refused as a whole only when the server is closing, or when the declarations cannot work
-- together (`sealOrRefuse`, as for the first view); a record that cannot be read is in the
-- export with its reason. A profile that cannot be read lists nothing else: its index is the
-- one list of the player's other records.
local PlayerDataTypes = require("../../PlayerDataTypes")
local RecordsTypes = require("../records/RecordsTypes")
local SessionTypes = require("../session/SessionTypes")
local ToolTypes = require("./ToolTypes")
local exportRecord = require("./exportRecord")
local idOf = require("../naming/idOf")
local parseOwnKey = require("../naming/parseOwnKey")
local readIndex = require("../records/readIndex")
local sealOrRefuse = require("../session/sealOrRefuse")
local subjectOf = require("../naming/subjectOf")

type Listed = { subject: PlayerDataTypes.Subject, order: number }

local function exportPlayer(
    context: SessionTypes.Context,
    userId: number
): PlayerDataTypes.Result<ToolTypes.PlayerExport>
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
    local profile, indexZone = exportRecord(context, userId, "player")
    local records: { ToolTypes.ExportedRecord } = { profile }
    local listed: { Listed } = {}
    local index: RecordsTypes.Index = readIndex(indexZone)
    for key, indexed in index do
        local own = parseOwnKey(key, userId)
        if own ~= nil then
            table.insert(listed, { subject = own, order = indexed.order })
        end
    end
    table.sort(listed, function(a: Listed, b: Listed): boolean
        return a.order < b.order
    end)
    for _, item in listed do
        local record = exportRecord(context, idOf(item.subject), item.subject.kind)
        table.insert(records, record)
    end
    context.services.report.count("records.exported", 1)
    return { ok = true, value = { userId = userId, records = records } }
end

return exportPlayer
