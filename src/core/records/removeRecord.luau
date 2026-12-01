-- Deletes a slot or a member record of a player (`deleteRecordAsync`, N8, design 29.3):
--
--   0. Refused ("Busy") when the record holds value on its way, here or in its key.
--   1. The profile's index marks the entry "deleting", and that save must land.
--   2 to 4. `finishDeletion`: fenced, removed, gone from the members and from the index.
--
-- A crash after step 1 leaves an entry the next load of the profile finishes (`completeIndex`).
-- The profile must be held here, and the index must list the record ("NotListed"). Yields.
local PlayerDataTypes = require("../../PlayerDataTypes")
local RecordsFormat = require("./RecordsFormat")
local RecordsTypes = require("./RecordsTypes")
local SessionTypes = require("../session/SessionTypes")
local deletionBlocked = require("./deletionBlocked")
local finishDeletion = require("./finishDeletion")
local heldSession = require("./heldSession")
local ownedRecord = require("./ownedRecord")
local readIndex = require("./readIndex")
local safeRun = require("../../libraries/safeRun")
local saveStep = require("./saveStep")
local writeIndexEntry = require("./writeIndexEntry")

local function removeRecord(context: SessionTypes.Context, id: PlayerDataTypes.Id): PlayerDataTypes.Reason?
    local owned: RecordsTypes.Owned?, wrong: PlayerDataTypes.Reason? = ownedRecord(context, id)
    local busy = context.recordsBusy
    if owned == nil or busy == nil or type(id) ~= "string" then
        return wrong or "WrongKind"
    elseif context.closing then
        return "Closing"
    end
    local profile = heldSession(context, owned.userId)
    if profile == nil then
        return "NotLoaded"
    elseif busy[id] then
        return "Busy"
    end
    local entry = readIndex(profile.zones[RecordsFormat.INDEX_ZONE])[owned.key]
    if entry == nil then
        return "NotListed"
    end
    local here = heldSession(context, id)
    if here ~= nil and deletionBlocked(context, here) then
        return "Busy"
    end
    busy[id] = true
    local function steps(): PlayerDataTypes.Reason?
        if entry.state ~= "deleting" then
            writeIndexEntry(profile, owned.key, { state = "deleting", order = entry.order })
            local unsaved: PlayerDataTypes.Reason? = saveStep(context, profile)
            if unsaved ~= nil then
                return unsaved
            end
        end
        return finishDeletion(context, profile, owned, id)
    end
    -- The mark is cleared whatever happens, and an error is reported with its stack.
    local reason: PlayerDataTypes.Reason? = nil
    local failure = safeRun(function()
        reason = steps()
    end)
    busy[id] = nil
    if failure ~= nil then
        context.raise(`the deletion of {id} raised: {failure.traceback}`)
        return "Raised"
    end
    return reason
end

return removeRecord
