-- Sends a transfer from a record this server holds to any other record (design 11.3, steps 1 and
-- 2). Never yields: the debit is in memory at once, and the delivery is observable through the
-- `Pending` it returns, which settles as done once the entry is durably in the target's record.
--
-- In one change of memory: the debit runs, the totals it lowered become the amounts of the entry
-- and the unique items it took out its `uniques` (measured, never declared), the pair's next
-- number is taken and the entry joins the outbox, and `sent` forgets the oldest idle targets past
-- `sentKept` (design 11.3, "Bounded memory"). They are then in the same snapshot and the same
-- write (T1). A save is asked for at once, and nothing leaves the source before a save that
-- carried the entry is `Saved`.
--
-- A `toId` that cannot name a record (`host.checkTarget`: 0, -5, 1.5, NaN, a number sent as a
-- string, nil) answers "Invalid", never raises. Every check comes before the debit, so a refusal changes nothing and settles the `Pending` at
-- once: "SameRecord", "NotLoaded", "NoTarget", "NotConfirmed", what `allow` answers (a closed
-- switch, the rate limit), "OutboxFull", "Invalid" (arguments a data store would refuse, or that
-- hold a buffer), or what the debit itself answered.
local InboxFormat = require("./InboxFormat")
local InboxTypes = require("./InboxTypes")
local Kura = require("./roblox_packages/Kura")
local deliverOutbox = require("./deliverOutbox")
local entryKey = require("./entryKey")
local forgetSent = require("./forgetSent")
local readCounters = require("./readCounters")
local readFloor = require("./readFloor")
local requestSave = require("./requestSave")
local sourceOf = require("./sourceOf")
local splitKey = require("./splitKey")
local storedDelivery = require("./storedDelivery")
local asTable = Kura.internal.asTable
local createPending = Kura.internal.createPending
local deepCopy = Kura.internal.deepCopy
local isStorable = Kura.internal.isStorable
local mergeLists = Kura.internal.mergeLists
local refusedPending = Kura.internal.refusedPending

local function refused(state: InboxTypes.State, id: string, reason: Kura.Reason, detail: unknown?): Kura.Pending<nil>
    return refusedPending(id, state.host.services.tasks.resume, state.raise, reason, detail)
end

local function send(
    state: InboxTypes.State,
    fromId: Kura.Id,
    toId: Kura.Id,
    transfer: InboxTypes.Transfer,
    args: unknown
): Kura.Pending<nil>
    local host = state.host
    if state.transfers[transfer.name] ~= transfer then
        error(`the transfer "{transfer.name}" was not declared by this inbox`, 0)
    end
    local from = host.recordOf(fromId)
    local badTarget = host.checkTarget(toId)
    if badTarget ~= nil then
        return refused(state, from, "Invalid", badTarget)
    end
    local to = host.recordOf(toId)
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
    local closed: Kura.Reason? = host.allow(session, transfer.channel)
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
    local floor = readFloor(host.zone(session, InboxFormat.ZONE_SENT_FLOOR))
    -- A pair starts above the creation time of its source's key in milliseconds, so a record
    -- created again after an erasure or a deletion numbers its transfers above every number its
    -- former self sent (X5, T3), and above the floor, so above every number of a pair the source
    -- forgot. No number is below the time of the send in milliseconds: a target judges how old
    -- a source's last transfer is by its number, and forgets it after `appliedKeepSeconds`.
    local previous = sent[to]
    local start = previous or math.max(state.firstSeq(fromId), floor)
    local seq = math.max(start + 1, math.floor(host.services.clocks.time()) * 1000)
    sent[to] = seq
    -- `after` tells the target what it must have applied to credit this one in memory: the pair's
    -- previous number, 0 for a pair this record never started, unknown once a pair was forgotten.
    local after: number? = if previous ~= nil then previous elseif floor == 0 then 0 else nil
    local entry: InboxTypes.Delivery = {
        from = from,
        to = to,
        seq = seq,
        after = after,
        operation = transfer.credit,
        args = carried,
        amounts = amounts,
        uniques = if next(debit.uniquesOut) ~= nil then mergeLists(debit.uniquesOut) else nil,
    }
    local key = entryKey(to, seq)
    outbox[key] = storedDelivery(entry)
    local busy: { [string]: boolean } = {}
    for outboxKey in outbox do
        local target = splitKey(outboxKey)
        if target ~= nil then
            busy[target] = true
        end
    end
    local kept, raised = forgetSent(sent, busy, floor, state.limits.sentKept)
    host.setZone(session, InboxFormat.ZONE_SENT, kept)
    if raised ~= floor then
        host.setZone(session, InboxFormat.ZONE_SENT_FLOOR, raised)
    end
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
