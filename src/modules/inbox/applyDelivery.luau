-- Credits one entry to the memory of the session that holds its target (design 11.3, step 4).
-- Never yields: the credit and `applied[source] = seq` are one change of memory, so they are in
-- the same snapshot and the same write, which also drops the entry from the inbox.
--
-- A credit that cannot be applied (its operation is unknown to this build, refuses or raises) is
-- parked, with `applied` advanced just the same: the pair is not blocked and the value is not
-- lost (while `parked` holds fewer than `parkedMaxEntries`; past it the entry waits in the inbox).
-- A credit refused for a reason that passes (value cannot move, a transaction holds the
-- slice) is left for later, and nothing changes.
--
-- The caller gives the entries of one source in ascending order, each with a sequence number
-- above `applied[source]`.
local InboxFormat = require("./InboxFormat")
local InboxTypes = require("./InboxTypes")
local KuraTypes = require("../../KuraTypes")
local asTable = require("../../libraries/asTable")
local checkCredit = require("./checkCredit")
local entryKey = require("./entryKey")
local readCounters = require("./readCounters")
local storedDelivery = require("./storedDelivery")

local function applyDelivery(
    state: InboxTypes.State,
    session: KuraTypes.Session,
    entry: InboxTypes.Delivery
): InboxTypes.CreditOutcome
    local host = state.host
    local credit = host.apply(session, entry.operation, entry.args, entry.from, "credit")
    local reason = credit.reason
    if not credit.ok and reason ~= nil and InboxFormat.TRANSIENT_REASONS[reason] then
        return "Later"
    end

    local applied = readCounters(host.zone(session, InboxFormat.ZONE_APPLIED))
    local parked: { [unknown]: unknown } = table.clone(asTable(host.zone(session, InboxFormat.ZONE_PARKED)) or {})
    if not credit.ok then
        local count = 0
        for _ in parked do
            count += 1
        end
        if count >= state.limits.parkedMaxEntries then
            -- `parked` is full: the entry waits in the inbox, its pair stopped, until support
            -- empties the zone. Nothing is lost and the zone stays bounded.
            host.services.report.count("inbox.parkedFull", 1)
            return "Later"
        end
    end
    applied[entry.from] = math.max(applied[entry.from] or 0, entry.seq)
    local credited = state.creditedAt[session.sessionId] or {}
    credited[entry.from] = host.services.clocks.clock()
    state.creditedAt[session.sessionId] = credited
    host.setZone(session, InboxFormat.ZONE_APPLIED, applied)
    if not credit.ok then
        parked[entryKey(entry.from, entry.seq)] = storedDelivery(entry)
        host.setZone(session, InboxFormat.ZONE_PARKED, parked)
        host.services.report.count("inbox.parked", 1)
        host.log("transfer", session, { outcome = "Parked", operation = entry.operation, counterpart = entry.from })
        host.services.report.warn(
            `inbox: parked {entryKey(entry.from, entry.seq)} for {entry.to}: "{entry.operation}" answered {reason or "nothing"}`
        )
        return "Parked"
    end

    local mismatch = checkCredit(entry, credit)
    if mismatch ~= nil then
        local message = `inbox: the credit "{entry.operation}" does not match its debit: {mismatch}`
        host.services.report.count("inbox.mismatch", 1)
        -- An error where the game is being developed, a warning where it is being played.
        if host.strict then
            host.services.report.fail(message)
        else
            host.services.report.warn(message)
        end
    end
    host.log("transfer", session, { outcome = "Credited", operation = entry.operation, counterpart = entry.from })
    return "Applied"
end

return applyDelivery
