-- One pass over the outbox of a held source: for each target, the entry with the lowest sequence
-- number, and no other (design 11.3, step 3). Yields at each deposit.
--
-- An entry is only taken to its target once a saved write of the source carried it (T1): the
-- debit is in the key before anything leaves. A target that refused or failed is not tried again
-- before its delay; the others are not held back by it.
--
-- Returns whether entries are left that this loop can still deliver, whether one was delivered,
-- and the seconds until the next try is due.
local InboxFormat = require("./InboxFormat")
local InboxTypes = require("./InboxTypes")
local Kura = require("./roblox_packages/Kura")
local acknowledge = require("./acknowledge")
local budgetIsLow = require("./budgetIsLow")
local deliverEntry = require("./deliverEntry")
local entryKey = require("./entryKey")
local readDeliveries = require("./readDeliveries")
local sortedEntries = require("./sortedEntries")
local asTable = Kura.internal.asTable
local nextBackoff = Kura.internal.nextBackoff

-- The target can never take the entry: erased, or it forgot its source and the entry is below its
-- floor (design 11.3, "Bounded memory"). Returning an entry to its sender is not in version 1: it
-- stays in the outbox, in the key, for support.
local function giveUp(
    state: InboxTypes.State,
    source: InboxTypes.Source,
    entry: InboxTypes.Delivery,
    reason: "Erased" | "TooOld"
)
    source.blocked[entry.to] = true
    state.host.services.report.count(if reason == "Erased" then "inbox.targetErased" else "inbox.tooOld", 1)
    for key, control in source.pendings do
        if string.sub(key, 1, #entry.to + 1) == entry.to .. InboxFormat.KEY_SEPARATOR then
            source.pendings[key] = nil
            control.settle("unresolved", { ok = false, reason = reason })
        end
    end
end

-- Whether the entry is still in the outbox in memory: one withdrawn while an earlier deposit of
-- this pass yielded is in the list read before it, and must not leave.
local function isWaiting(host: Kura.Host, source: InboxTypes.Source, key: string): boolean
    local current: { [unknown]: unknown }? = asTable(host.zone(source.session, InboxFormat.ZONE_OUTBOX))
    return current ~= nil and current[key] ~= nil
end

local function deliverRound(state: InboxTypes.State, source: InboxTypes.Source): (boolean, boolean, number)
    local host = state.host
    local services = host.services
    local remaining, progressed = false, false
    local wait: number = InboxFormat.DELIVERY_IDLE_SECONDS
    local handled: { [string]: boolean } = {}
    local outbox = readDeliveries(host.zone(source.session, InboxFormat.ZONE_OUTBOX), source.session.record, true)
    for _, entry in sortedEntries(outbox, true) do
        local target = entry.to
        local key = entryKey(target, entry.seq)
        if handled[target] or source.blocked[target] or not isWaiting(host, source, key) then
            continue
        end
        handled[target] = true
        remaining = true
        if not source.durable[key] then
            continue
        end
        local due = source.retryAt[target]
        local now = services.clocks.clock()
        if due ~= nil and now < due then
            wait = math.min(wait, due - now)
            continue
        end

        -- A write that can wait (E3): put off while the budget of the server is low, before the
        -- entry can no longer be withdrawn.
        if budgetIsLow(services) then
            services.report.count("inbox.deposit.deferred", 1)
            wait = math.min(wait, InboxFormat.BUDGET_RECHECK_SECONDS)
            continue
        end

        -- From here the entry may reach its target: it can no longer be withdrawn (design 32.5).
        source.unsent[key] = nil
        local answer = deliverEntry(state, entry)
        if answer == "Delivered" then
            acknowledge(state, source, entry)
            progressed = true
        elseif answer == "Erased" then
            giveUp(state, source, entry, "Erased")
        elseif answer == "TooOld" then
            giveUp(state, source, entry, "TooOld")
        elseif answer ~= "Later" then
            local attempt = (source.attempts[target] or 0) + 1
            source.attempts[target] = attempt
            local delay = nextBackoff(
                InboxFormat.DELIVERY_RETRY_SECONDS,
                InboxFormat.DELIVERY_RETRY_LAST_SECONDS,
                attempt,
                InboxFormat.DELIVERY_RETRY_JITTER,
                services.random.next()
            )
            source.retryAt[target] = services.clocks.clock() + delay
            wait = math.min(wait, delay)
            services.report.count(if answer == "InboxFull" then "inbox.deposit.full" else "inbox.deposit.failed", 1)
        end
        if not host.isHeld(source.session) then
            return false, progressed, wait
        end
    end
    return remaining, progressed, wait
end

return deliverRound
