-- Withdraws a transfer its sender sent and that cannot have reached anyone yet, and gives the
-- sender back what the debit took (requirement T3, design 32.5). Never yields.
--
-- Only an entry this session sent and whose delivery it has not started (`source.unsent`): no
-- deposit of it was ever tried, by this server or by any other, so no target holds it and none
-- can take it. A deposit is only ever made by the owner of the source while it holds the record,
-- or by a sweeper on a key nobody holds; this session holds the key since it sent the entry. An
-- entry the load found in the outbox may have been deposited by the session before, and is never
-- withdrawn. Once the delivery loop starts a deposit, the entry is no longer withdrawable, so an
-- entry is either credited once or given back once, never both.
--
-- The give-back is the transfer's credit, applied to the sender with the entry's arguments (origin
-- `restore`), and the removal of the entry from the outbox: one change of memory, so they reach
-- the key in the same write. `sent` keeps its number: a sequence number never goes down, and the
-- target credits the next entry of the pair over the gap, as it credits any entry above `applied`.
-- The `Pending` of the send settles as failed, with `Withdrawn`.
local InboxFormat = require("./InboxFormat")
local InboxTypes = require("./InboxTypes")
local KuraTypes = require("../../KuraTypes")
local asTable = require("../../libraries/asTable")
local readDelivery = require("./readDelivery")

local function withdraw(state: InboxTypes.State, fromId: KuraTypes.Id, key: string): KuraTypes.Result<nil>
    local host = state.host
    local session = host.sessionOf(host.recordOf(fromId))
    if session == nil then
        return { ok = false, reason = "NotLoaded" }
    end
    local stored: { [unknown]: unknown } = asTable(host.zone(session, InboxFormat.ZONE_OUTBOX)) or {}
    local entry = readDelivery(stored[key], key, session.record, true)
    local source = state.sources[session.sessionId]
    if entry == nil or source == nil or not source.unsent[key] then
        return { ok = false, reason = "TooLate" }
    elseif not host.canMoveValue(session) then
        return { ok = false, reason = "NotConfirmed" }
    end
    local given = host.apply(session, entry.operation, entry.args, entry.to, "restore")
    if not given.ok then
        return { ok = false, reason = given.reason or "Refused", detail = given.detail }
    end
    local outbox: { [unknown]: unknown } = {}
    for storedKey, value in stored do
        if storedKey ~= key then
            outbox[storedKey] = value
        end
    end
    host.setZone(session, InboxFormat.ZONE_OUTBOX, outbox)
    source.unsent[key] = nil
    source.durable[key] = nil
    host.log("transfer", session, { outcome = "Withdrawn", operation = entry.operation, counterpart = entry.to })
    local control = source.pendings[key]
    if control ~= nil then
        source.pendings[key] = nil
        control.settle("failed", { ok = false, reason = "Withdrawn" })
    end
    return { ok = true, value = nil }
end

return withdraw
