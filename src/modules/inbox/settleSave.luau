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
local applyInbox = require("./applyInbox")
local asTable = require("../../libraries/asTable")
local deliverOutbox = require("./deliverOutbox")
local raiseCounters = require("./raiseCounters")
local readCounters = require("./readCounters")
local sourceOf = require("./sourceOf")
local wakeSources = require("./wakeSources")

local function settleSave(
    state: InboxTypes.State,
    session: InboxTypes.Session,
    outcome: InboxTypes.SaveOutcome,
    seen: { [string]: unknown },
    save: InboxTypes.SaveContext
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
        if next(carried) ~= nil then
            local source = sourceOf(state, session)
            for key in carried do
                if type(key) == "string" then
                    source.durable[key] = true
                end
            end
            deliverOutbox(state, source)
        end
        raiseCounters(state, session, InboxFormat.ZONE_SENT, seen[InboxFormat.ZONE_SENT])
        raiseCounters(state, session, InboxFormat.ZONE_APPLIED, seen[InboxFormat.ZONE_APPLIED])
        applyInbox(state, session, seen[InboxFormat.ZONE_INBOX])
    end
    wakeSources(state)
end

return settleSave
