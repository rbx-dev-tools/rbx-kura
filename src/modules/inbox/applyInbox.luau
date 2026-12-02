-- Credits the entries of an inbox to the session that holds the record (design 11.3, step 4): for
-- each source, those with a sequence number above `applied[source]`, in ascending order. Never
-- yields. An entry at or below `applied` was credited already and is only waiting for the write
-- that removes it. A credit refused for now stops its source there, so the order is kept; the
-- entry is still in the key and comes back with the next save.
--
-- `inbox` is the zone as a committed write of this session saw it, or as the load found it.
local InboxFormat = require("./InboxFormat")
local InboxTypes = require("./InboxTypes")
local KuraTypes = require("../../KuraTypes")
local applyDelivery = require("./applyDelivery")
local readCounters = require("./readCounters")
local readDeliveries = require("./readDeliveries")
local sortedEntries = require("./sortedEntries")

local function applyInbox(state: InboxTypes.State, session: KuraTypes.Session, inbox: unknown)
    local host = state.host
    local waiting: { [string]: boolean } = {}
    for _, entry in sortedEntries(readDeliveries(inbox, session.record, false), false) do
        if not waiting[entry.from] then
            local applied = readCounters(host.zone(session, InboxFormat.ZONE_APPLIED))[entry.from] or 0
            if entry.seq > applied and applyDelivery(state, session, entry) == "Later" then
                waiting[entry.from] = true
            end
        end
    end
end

return applyInbox
