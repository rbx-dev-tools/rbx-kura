-- Steps 2 to 4 of the deletion of a slot or a member record (N8, design 29.3), once its entry in
-- the profile's index says "deleting" and that save landed. Each step can be made again, so
-- `completeIndex` runs them again after a crash:
--
--   2. and 3. The record is released here, fenced and its key removed (`eraseRecord`).
--   4. The player leaves the members of the world, when this server holds the world, and the
--      entry leaves the index: both written by the next saves.
--
-- A record with value on its way refuses all of it ("Busy"). Nil when the record is gone, or the
-- reason the deletion stops, its entry still "deleting". Yields.
local PlayerDataTypes = require("../../PlayerDataTypes")
local RecordsTypes = require("./RecordsTypes")
local SessionTypes = require("../session/SessionTypes")
local eraseRecord = require("./eraseRecord")
local heldSession = require("./heldSession")
local writeIndexEntry = require("./writeIndexEntry")
local writeMember = require("./writeMember")

local function finishDeletion(
    context: SessionTypes.Context,
    profile: SessionTypes.Session,
    owned: RecordsTypes.Owned,
    id: PlayerDataTypes.Id
): PlayerDataTypes.Reason?
    local stopped: PlayerDataTypes.Reason? = eraseRecord(context, id, owned.userId)
    if stopped ~= nil then
        return stopped
    end
    local worldId = owned.world
    local world = if worldId ~= nil then heldSession(context, worldId) else nil
    if world ~= nil then
        writeMember(world, owned.userId, nil)
    end
    if heldSession(context, owned.userId) == profile then
        writeIndexEntry(profile, owned.key, nil)
    end
    return nil
end

return finishDeletion
