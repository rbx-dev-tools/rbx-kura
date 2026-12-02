-- Finishes, after the load of a profile, what a creation or a deletion left under way (N8,
-- design 29.3). Runs in a task of its own, so the load is not delayed; each entry the index held
-- at the load is looked at once:
--
--   "creating"  the record's key is read once: present, the entry becomes "ready"; absent, the
--               entry leaves, and the game creates the record again if it still wants it
--   "deleting"  steps 2 to 4 run again (`finishDeletion`); a record another server still holds
--               is tried again a few times, then left to the next load of the profile
--
-- An entry this server is creating or deleting right now is left alone, and nothing is written
-- once the profile is no longer held. Yields.
local KuraTypes = require("../../KuraTypes")
local RecordsFormat = require("./RecordsFormat")
local SessionFormat = require("../session/SessionFormat")
local SessionTypes = require("../session/SessionTypes")
local announceRepair = require("./announceRepair")
local finishDeletion = require("./finishDeletion")
local heldSession = require("./heldSession")
local idOf = require("../naming/idOf")
local nameRecord = require("../naming/nameRecord")
local ownedRecord = require("./ownedRecord")
local parseOwnKey = require("../naming/parseOwnKey")
local readFresh = require("../session/readFresh")
local readIndex = require("./readIndex")
local safeRun = require("../../libraries/safeRun")
local writeIndexEntry = require("./writeIndexEntry")

local function completeIndex(context: SessionTypes.Context, profile: SessionTypes.Session, index: unknown)
    local userId = profile.userId
    local busy = context.recordsBusy
    if userId == nil or busy == nil then
        return
    end
    for key, entry in readIndex(index) do
        local subject = parseOwnKey(key, userId)
        if subject == nil or entry.state == "ready" then
            continue
        end
        local id = idOf(subject)
        local owned = ownedRecord(context, id)
        if owned == nil or busy[id] then
            continue
        end
        busy[id] = true
        local failure = safeRun(function()
            if entry.state == "creating" then
                local name = nameRecord(context.naming, id, context.services.server.isStudio)
                local fresh = readFresh(context, name, SessionFormat.CALL_TIMEOUT_SECONDS)
                local now = readIndex(profile.zones[RecordsFormat.INDEX_ZONE])[key]
                if
                    fresh ~= nil
                    and heldSession(context, userId) == profile
                    and now ~= nil
                    and now.state == "creating"
                then
                    writeIndexEntry(
                        profile,
                        key,
                        if fresh.value ~= nil then { state = "ready", order = now.order } else nil
                    )
                    announceRepair(context, profile, id, if fresh.value ~= nil then "Ready" else "Dropped")
                end
            else
                for try = 1, RecordsFormat.COMPLETE_TRIES do
                    if heldSession(context, userId) ~= profile or context.closing then
                        break
                    end
                    local reason: KuraTypes.Reason? = finishDeletion(context, profile, owned, id)
                    if reason == nil then
                        announceRepair(context, profile, id, "Deleted")
                        break
                    elseif reason == "Busy" then
                        -- Value on its way: the next load of the profile tries again.
                        break
                    elseif try < RecordsFormat.COMPLETE_TRIES then
                        context.services.tasks.wait(RecordsFormat.COMPLETE_RETRY_SECONDS)
                    end
                end
            end
        end)
        busy[id] = nil
        if failure ~= nil then
            context.raise(`the completion of {id} raised: {failure.traceback}`)
        end
    end
end

return completeIndex
