-- What the module does after a write of the owner (the `afterSave` of the plug-in, design 11.1
-- and 11.3). Only a `Saved` write tells anything: its last transform ran on the value the key
-- held, while a cancelled one may have looked at this server's cache (design 6.5).
--
-- - The outbox entries of the snapshot are now in the key: they may leave (step 2).
-- - `applied` of the snapshot is now in the key: the credits given in memory before the snapshot
--   are confirmed, for the sources that wait on them (local delivery).
-- - The inbox the transform saw is credited to memory (step 4); the next write carries the
--   credits, their marks and an inbox without them.
local InboxFormat = require("./InboxFormat")
local InboxTypes = require("./InboxTypes")
local KuraTypes = require("../../KuraTypes")
local applyInbox = require("./applyInbox")
local asTable = require("../../libraries/asTable")
local deliverOutbox = require("./deliverOutbox")
local forgetApplied = require("./forgetApplied")
local raiseCounters = require("./raiseCounters")
local readCounters = require("./readCounters")
local sourceOf = require("./sourceOf")
local wakeSources = require("./wakeSources")

local function settleSave(
    state: InboxTypes.State,
    session: KuraTypes.Session,
    outcome: KuraTypes.SaveOutcome,
    seen: { [string]: unknown },
    save: KuraTypes.SaveContext
)
    if outcome ~= "Saved" then
        return
    end
    local host = state.host
    local held = host.isHeld(session)
    if held then
        -- The key holds the larger of what it had and what the snapshot carried (mergeInbox).
        local inKey = readCounters(seen[InboxFormat.ZONE_APPLIED])
        for partner, seq in readCounters(save.memory[InboxFormat.ZONE_APPLIED]) do
            inKey[partner] = math.max(seq, inKey[partner] or 0)
        end
        state.savedApplied[session.sessionId] = inKey

        local carried: { [unknown]: unknown } = asTable(save.memory[InboxFormat.ZONE_OUTBOX]) or {}
        -- An entry of the snapshot that was acknowledged while the save was in flight is gone
        -- from memory: only those still there are waiting to leave.
        local waiting: { [unknown]: unknown } = asTable(host.zone(session, InboxFormat.ZONE_OUTBOX)) or {}
        local leaving = false
        for key in carried do
            if type(key) == "string" and waiting[key] ~= nil then
                sourceOf(state, session).durable[key] = true
                leaving = true
            end
        end
        if leaving then
            deliverOutbox(state, sourceOf(state, session))
        end
        raiseCounters(state, session, InboxFormat.ZONE_SENT, InboxFormat.ZONE_SENT_FLOOR, seen)
        raiseCounters(state, session, InboxFormat.ZONE_APPLIED, InboxFormat.ZONE_APPLIED_FLOOR, seen)
        applyInbox(state, session, seen[InboxFormat.ZONE_INBOX])
        forgetApplied(state, session)
    end
    wakeSources(state)
end

return settleSave
