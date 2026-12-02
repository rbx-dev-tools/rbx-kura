-- Applies one order to the memory of the session that holds its record (design 33.1). Never
-- yields: the effect and the order's id among the done are one change of memory, so they are in
-- the same snapshot and the same write, which also drops the order from `meta.orders`.
--
--   hold     sets the hold zone: value stops moving out of the record ("OnHold")
--   lift     clears it
--   apply    runs the named operation as the owner, all or nothing, with the origin "order". A
--            refund (`purchase` set) first finds its purchase among the receipts, or is refused
--            with "NotGranted": recorded, nothing taken
--
-- An operation refused for a reason that passes (the lease is not confirmed, a transaction holds
-- the slice) leaves the order for later, and nothing changes. Refused for any other reason (the
-- operation is unknown to this build, returned nil, raised), the order is done with its reason
-- kept in `ordersRefused` as a summary (kind, sender, operation, reason, time), so a tool reads it
-- and it is never tried again.
local KuraTypes = require("../../KuraTypes")
local OrdersFormat = require("./OrdersFormat")
local OrdersTypes = require("./OrdersTypes")
local ReceiptFormat = require("../receipts/ReceiptFormat")
local asTable = require("../../libraries/asTable")
local exhaustiveMatch = require("../../libraries/exhaustiveMatch")
local keepNewest = require("../../libraries/keepNewest")
local readNumbers = require("../../libraries/readNumbers")
local readRefused = require("./readRefused")

local function markDone(host: KuraTypes.Host, session: KuraTypes.Session, id: string): number
    local done = readNumbers(host.zone(session, OrdersFormat.ZONE_DONE))
    local number = 0
    for _, seen in done do
        number = math.max(number, seen)
    end
    number += 1
    done[id] = number
    host.setZone(session, OrdersFormat.ZONE_DONE, keepNewest(done, OrdersFormat.DONE_KEPT))
    return number
end

local function refuse(
    host: KuraTypes.Host,
    session: KuraTypes.Session,
    id: string,
    order: OrdersTypes.SupportOrder,
    reason: KuraTypes.Reason
): OrdersTypes.ApplyOutcome
    local number = markDone(host, session, id)
    local refused = readRefused(host.zone(session, OrdersFormat.ZONE_REFUSED))
    refused[id] = {
        kind = order.kind,
        by = order.by,
        operation = order.operation,
        reason = reason,
        at = host.services.clocks.time(),
        number = number,
    }
    local numbers: { [string]: number } = {}
    for refusedId, entry in refused do
        numbers[refusedId] = entry.number
    end
    local kept: { [string]: OrdersTypes.RefusedOrder } = {}
    for keptId in keepNewest(numbers, OrdersFormat.REFUSED_KEPT) do
        kept[keptId] = refused[keptId]
    end
    host.setZone(session, OrdersFormat.ZONE_REFUSED, kept)
    host.services.report.count(OrdersFormat.COUNT_REFUSED, 1)
    host.services.report.warn(`orders: refused {id} for {session.record}: {reason}`)
    return "Refused"
end

local function applyOrder(
    state: OrdersTypes.State,
    session: KuraTypes.Session,
    id: string,
    order: OrdersTypes.SupportOrder
): OrdersTypes.ApplyOutcome
    local host = state.host
    local kind: OrdersTypes.OrderKind = order.kind
    if kind == "hold" then
        host.setZone(session, OrdersFormat.ZONE_HOLD, { order = id, by = order.by, note = order.note })
        markDone(host, session, id)
        host.services.report.count(OrdersFormat.COUNT_HELD, 1)
        return "Applied"
    elseif kind == "lift" then
        host.setZone(session, OrdersFormat.ZONE_HOLD, nil)
        markDone(host, session, id)
        host.services.report.count(OrdersFormat.COUNT_LIFTED, 1)
        return "Applied"
    elseif kind == "apply" then
        local operation = order.operation
        if operation == nil then
            return refuse(host, session, id, order, "Invalid")
        end
        local purchase = order.purchase
        if purchase ~= nil then
            local granted: { [unknown]: unknown } = asTable(host.zone(session, ReceiptFormat.ZONE)) or {}
            if granted[purchase] == nil then
                return refuse(host, session, id, order, "NotGranted")
            end
        end
        state.applying[session] = true
        local moved = host.apply(session, operation, order.args, nil, "order")
        state.applying[session] = nil
        local reason: KuraTypes.Reason? = moved.reason
        if not moved.ok then
            if reason ~= nil and OrdersFormat.TRANSIENT_REASONS[reason] then
                return "Later"
            end
            if reason == nil then
                return refuse(host, session, id, order, "Refused")
            end
            return refuse(host, session, id, order, reason)
        end
        markDone(host, session, id)
        host.services.report.count(OrdersFormat.COUNT_APPLIED, 1)
        return "Applied"
    end
    return exhaustiveMatch(kind)
end

return applyOrder
