-- The calls of an instance on the records of a player (N7, N8, design 29.3), built once by
-- `createPlayerData` over its context. Without kinds declared every call that names a slot or a
-- member record answers "WrongKind", and the lists are empty.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("../session/SessionTypes")
local addRecord = require("./addRecord")
local idOf = require("../naming/idOf")
local listMembers = require("./listMembers")
local listRecords = require("./listRecords")
local removeRecord = require("./removeRecord")
local subjectOf = require("../naming/subjectOf")

local function createRecordsApi(context: SessionTypes.Context)
    return {
        createRecordAsync = function(id: PlayerDataTypes.Id): PlayerDataTypes.Result<PlayerDataTypes.Session>
            local session, reason: PlayerDataTypes.Reason? = addRecord(context, id)
            if session == nil then
                return { ok = false, reason = reason or "Cancelled" }
            end
            return { ok = true, value = session.handle }
        end,
        deleteRecordAsync = function(id: PlayerDataTypes.Id): PlayerDataTypes.Result<nil>
            local reason: PlayerDataTypes.Reason? = removeRecord(context, id)
            if reason ~= nil then
                return { ok = false, reason = reason }
            end
            return { ok = true, value = nil }
        end,
        listRecords = function(userId: number): { PlayerDataTypes.ListedRecord }
            return listRecords(context, userId)
        end,
        listMembers = function(worldId: string): { PlayerDataTypes.Member }
            return listMembers(context, worldId)
        end,
        idOf = idOf,
        subjectOf = subjectOf,
    }
end

return createRecordsApi
