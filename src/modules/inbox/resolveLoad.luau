-- What the module does when a record is loaded (the `resolveOnLoad` of the plug-in, design 11.3).
-- Never yields, and never fails a load.
--
-- - The inbox the record held is credited to memory: gifts sent while the player was away.
-- - Every outbox entry the record held is in the key by definition, so its delivery starts
--   again: this is how a transfer whose source server crashed after the debit reaches its target
--   (`giftThenCrash`).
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

local function resolveLoad(state: InboxTypes.State, session: KuraTypes.Session, seen: { [string]: unknown }): boolean
    state.savedApplied[session.sessionId] = readCounters(seen[InboxFormat.ZONE_APPLIED])
    raiseCounters(state, session, InboxFormat.ZONE_SENT, InboxFormat.ZONE_SENT_FLOOR, seen)
    raiseCounters(state, session, InboxFormat.ZONE_APPLIED, InboxFormat.ZONE_APPLIED_FLOOR, seen)
    applyInbox(state, session, seen[InboxFormat.ZONE_INBOX])
    forgetApplied(state, session)

    local stored: { [unknown]: unknown } = asTable(seen[InboxFormat.ZONE_OUTBOX]) or {}
    if next(stored) ~= nil then
        local source = sourceOf(state, session)
        for key in stored do
            if type(key) == "string" then
                source.durable[key] = true
            end
        end
        deliverOutbox(state, source)
    end
    return true
end

return resolveLoad
