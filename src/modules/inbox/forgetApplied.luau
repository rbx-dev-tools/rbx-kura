-- Forgets the sources a held target has not heard from for `appliedKeepSeconds` (design 11.3,
-- "Bounded memory"). Never yields. Called after a `Saved` write and after the load.
--
-- A source is forgotten only when its number is older than the window and the key already holds
-- it (`savedApplied`): the write that stored it also dropped from the inbox every entry at or
-- below it (`mergeInbox`), and any deposit since was refused as already applied. Nor within the
-- window of a credit this session gave the source (`creditedAt`): an entry that waited long on its
-- way is credited with an old number, and its sender, whose confirmation comes from this memory
-- or this key, must see it before the source is forgotten, or its next look meets the floor and
-- leaves the entry in its outbox, applied but never acknowledged. Each source
-- forgotten raises `appliedFloor` to its number, in the same change of memory. From then on an
-- entry of a source the target does not remember is refused at or below the floor ("TooOld":
-- it may be one the target applied), and credited above it: a source's numbers are never below
-- the time of their send, so a transfer sent after the window opened is above every number
-- forgotten, and one waiting in the inbox was deposited above the floor of its time and is
-- credited as any entry of a new source.
local InboxFormat = require("./InboxFormat")
local InboxTypes = require("./InboxTypes")
local KuraTypes = require("../../KuraTypes")
local readCounters = require("./readCounters")
local readFloor = require("./readFloor")

local function forgetApplied(state: InboxTypes.State, session: KuraTypes.Session)
    local host = state.host
    local saved = state.savedApplied[session.sessionId]
    if saved == nil then
        return
    end
    local applied = readCounters(host.zone(session, InboxFormat.ZONE_APPLIED))
    local floor = readFloor(host.zone(session, InboxFormat.ZONE_APPLIED_FLOOR))
    local before = (host.services.clocks.time() - state.limits.appliedKeepSeconds) * 1000
    local credited = state.creditedAt[session.sessionId] or {}
    local now = host.services.clocks.clock()
    local raised = floor
    local forgot = false
    for source, seq in applied do
        local at: number? = credited[source]
        local quiet = at == nil or now - at >= state.limits.appliedKeepSeconds
        if seq < before and quiet and (saved[source] or 0) >= seq then
            applied[source] = nil
            raised = math.max(raised, seq)
            forgot = true
        end
    end
    if forgot then
        host.setZone(session, InboxFormat.ZONE_APPLIED, applied)
        if raised ~= floor then
            host.setZone(session, InboxFormat.ZONE_APPLIED_FLOOR, raised)
        end
        host.services.report.count("inbox.forgotten", 1)
    end
end

return forgetApplied
