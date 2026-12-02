-- Sends a transfer from a record this server holds to any other record (design 11.3, steps 1 and
-- 2). Never yields: the debit is in memory at once, and the delivery is observable through the
-- `Pending` it returns, which settles as done once the entry is durably in the target's record.
--
-- In one change of memory: the debit runs, the totals it lowered become the amounts of the entry
-- and the unique items it took out its `uniques` (measured, never declared), `sent[target] + 1`
-- gives the sequence number (from the creation time of the source's key for a new pair), and the entry joins the outbox. They are then in the same snapshot
-- and the same write (T1). A save is asked for at once, and nothing leaves the source before a
-- save that carried the entry is `Saved`.
--
-- Every check comes before the debit, so a refusal changes nothing and settles the `Pending` at
-- once: "SameRecord", "NotLoaded", "NoTarget", "NotConfirmed", what `allow` answers (a closed
-- switch, the rate limit), "OutboxFull", "Invalid" (arguments a data store would refuse, or that
-- hold a buffer), or what the debit itself answered.
local InboxFormat = require("./InboxFormat")
local InboxTypes = require("./InboxTypes")
local KuraTypes = require("../../KuraTypes")
local asTable = require("../../libraries/asTable")
local createPending = require("../../libraries/createPending")
local deepCopy = require("../../libraries/deepCopy")
local deliverOutbox = require("./deliverOutbox")
local entryKey = require("./entryKey")
local isStorable = require("../../libraries/isStorable")
local mergeLists = require("../../libraries/mergeLists")
local readCounters = require("./readCounters")
local refusedPending = require("../../libraries/refusedPending")
local requestSave = require("./requestSave")
local sourceOf = require("./sourceOf")

local function refused(
    state: InboxTypes.State,
    id: string,
    reason: KuraTypes.Reason,
    detail: unknown?
): KuraTypes.Pending<nil>
    return refusedPending(id, state.host.services.tasks.resume, state.raise, reason, detail)
end

local function send(
    state: InboxTypes.State,
    fromId: KuraTypes.Id,
    toId: KuraTypes.Id,
    transfer: InboxTypes.Transfer,
    args: unknown
): KuraTypes.Pending<nil>
    local host = state.host
    if state.transfers[transfer.name] ~= transfer then
        error(`the transfer "{transfer.name}" was not declared by this inbox`, 0)
    end
    local from, to = host.recordOf(fromId), host.recordOf(toId)
    local label = `{from}>{to}`
    local session = host.sessionOf(from)
    if from == to then
        return refused(state, label, "SameRecord")
    elseif session == nil then
        return refused(state, label, "NotLoaded")
    elseif host.locate(to) == nil then
        return refused(state, label, "NoTarget")
    elseif not host.canMoveValue(session) then
        return refused(state, label, "NotConfirmed")
    end
    local closed: KuraTypes.Reason? = host.allow(session, transfer.channel)
    if closed ~= nil then
        return refused(state, label, closed)
    end
    local outbox: { [unknown]: unknown } = {}
    local waiting = 0
    local stored: { [unknown]: unknown } = asTable(host.zone(session, InboxFormat.ZONE_OUTBOX)) or {}
    for key, value in stored do
        outbox[key] = value
        waiting += 1
    end
    if waiting >= state.limits.outboxMaxEntries then
        return refused(state, label, "OutboxFull")
    end
    local carried: unknown = nil
    if args ~= nil then
        -- No buffer: the credit writes the arguments into a live value of the target, which refuses
        -- one (checkSlice), and that refusal would come after the debit and park the entry. Binary
        -- data travels encoded as text, never as raw bytes in a string, which are refused when
        -- they are not UTF-8 (docs/values.md, section 1).
        local storable, problem = isStorable(args, { refuseBuffers = true })
        if not storable then
            return refused(state, label, "Invalid", problem)
        end
        -- A copy: the entry lives in a zone, and a zone is never changed in place.
        carried = deepCopy(args)
    end

    local debit = host.apply(session, transfer.debit, carried, to, "debit")
    if not debit.ok then
        return refused(state, label, debit.reason or "Refused", debit.detail)
    end
    local amounts: { [string]: number } = {}
    for total, moved in debit.deltas do
        if moved < 0 then
            amounts[total] = -moved
        end
    end
    local sent = readCounters(host.zone(session, InboxFormat.ZONE_SENT))
    -- A pair's first number is the time its source's key was created, in milliseconds: a record
    -- created again after an erasure or a deletion numbers its transfers above every number its
    -- former self sent, which a target may still count as applied (X5, T3).
    local previous = sent[to]
    local seq = (previous or state.firstSeq(fromId)) + 1
    sent[to] = seq
    local entry: InboxTypes.Delivery = {
        from = from,
        to = to,
        seq = seq,
        after = previous or 0,
        operation = transfer.credit,
        args = carried,
        amounts = amounts,
        uniques = if next(debit.uniquesOut) ~= nil then mergeLists(debit.uniquesOut) else nil,
    }
    local key = entryKey(to, seq)
    outbox[key] = entry
    host.setZone(session, InboxFormat.ZONE_SENT, sent)
    host.setZone(session, InboxFormat.ZONE_OUTBOX, outbox)
    host.log("transfer", session, { outcome = "Sent", operation = transfer.name, counterpart = to })

    local control = createPending(`{from}>{key}`, state.host.services.tasks.resume, state.raise)
    local source = sourceOf(state, session)
    source.pendings[key] = control
    source.unsent[key] = true
    requestSave(state, source)
    deliverOutbox(state, source)
    return control.pending
end

return send
