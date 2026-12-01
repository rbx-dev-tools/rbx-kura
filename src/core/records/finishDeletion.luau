-- Steps 2 to 4 of the deletion of a slot or a member record (N8, design 29.3), once its entry in
-- the profile's index says "deleting" and that save landed. Each step can be made again, so
-- `completeIndex` runs them again after a crash:
--
--   2. The record is released here if this server holds it, then fenced: the erasure mark of X5
--      is written in one conditional write (`fenceRecord`), so a session elsewhere that still
--      believes it holds the record gets `NotOwned` at its next save. A record another server
--      holds is taken first by a quiet load, which waits until its holder is gone and never
--      takes it from a live one ("Held").
--   3. The key is removed.
--   4. The player leaves the members of the world, when this server holds the world, and the
--      entry leaves the index: both written by the next saves.
--
-- A record with value on its way refuses all of it ("Busy"). Nil when the record is gone, or the
-- reason the deletion stops, its entry still "deleting". Yields.
local PlayerDataTypes = require("../../PlayerDataTypes")
local RecordsTypes = require("./RecordsTypes")
local SessionTypes = require("../session/SessionTypes")
local deletionBlocked = require("./deletionBlocked")
local fenceRecord = require("./fenceRecord")
local heldSession = require("./heldSession")
local loadSession = require("../session/loadSession")
local nameRecord = require("../naming/nameRecord")
local releaseHere = require("./releaseHere")
local removeKey = require("./removeKey")
local writeIndexEntry = require("./writeIndexEntry")
local writeMember = require("./writeMember")

local function finishDeletion(
    context: SessionTypes.Context,
    profile: SessionTypes.Session,
    owned: RecordsTypes.Owned,
    id: PlayerDataTypes.Id
): PlayerDataTypes.Reason?
    local name = nameRecord(context.naming, id, context.services.server.isStudio)
    local here = context.sessions[name.store .. "/" .. name.key]
    if here ~= nil and here.state == "Held" and deletionBlocked(context, here) then
        return "Busy"
    end
    local unreleased: PlayerDataTypes.Reason? = releaseHere(context, here)
    if unreleased ~= nil then
        return unreleased
    end
    local fenced: RecordsTypes.Fenced = fenceRecord(context, name, owned.userId)
    if fenced == "Held" then
        -- Another server holds it, or did and stopped: a quiet load takes it once its holder is
        -- gone, and gives it back at once.
        local taken: SessionTypes.Session?, reason: PlayerDataTypes.Reason? = loadSession(context, id, nil, "quiet")
        if taken ~= nil then
            local blocked = deletionBlocked(context, taken)
            unreleased = releaseHere(context, taken)
            if blocked then
                return "Busy"
            elseif unreleased ~= nil then
                return unreleased
            end
            fenced = fenceRecord(context, name, owned.userId)
        elseif reason == "Erased" then
            -- Fenced meanwhile, by an earlier try of this deletion: the key is left to remove.
            fenced = "Fenced"
        else
            return reason or "Held"
        end
    end
    if fenced == "Held" then
        return "Held"
    elseif fenced == "Busy" then
        return "Busy"
    elseif fenced == "Failed" then
        return "SaveFailed"
    elseif fenced == "Fenced" and not removeKey(context, name) then
        return "SaveFailed"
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
