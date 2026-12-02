-- What placing an order does to one stored value of the record's key (design 33.1, write 3 of
-- 6.3). A pure function: nothing in it assumes the value is the latest, so it is evaluated again
-- at every run of the transform and once more on a fresh read before a cancel is believed (6.5).
--
--   absent                                    a record with no owner and the order    Added
--   not a record of a known format            nothing                                 Corrupt, NewerData
--   erased                                    nothing                                 Erased
--   the id is among the orders done           nothing                                 AlreadyDone
--   the id is in the zone                     nothing                                 AlreadyThere
--   the zone or the sender is at its quota    nothing                                 Full
--   otherwise                                 the record with the order               Added
--
-- It changes `meta.orders` and `meta.written` only: never the data, the owner, `renewCount` or
-- the epoch, so a placement is never a sign of life of the holder (6.3). An order is never removed
-- here: only the owner's write removes one, with its effect. `order.seq` is replaced by one more
-- than the highest in the zone.
local OrdersFormat = require("./OrdersFormat")
local OrdersTypes = require("./OrdersTypes")
local RecordFormat = require("../../core/record/RecordFormat")
local RecordTypes = require("../../core/record/RecordTypes")
local asTable = require("../../libraries/asTable")
local readNumbers = require("../../libraries/readNumbers")
local readOrder = require("./readOrder")
local readRecord = require("../../core/record/readRecord")

local function decideOrder(
    value: unknown,
    orderId: string,
    order: OrdersTypes.SupportOrder,
    limits: OrdersTypes.Limits,
    written: RecordTypes.Written
): (OrdersTypes.PlaceDecision, RecordTypes.Record?)
    if value == nil then
        -- Nobody holds it and nobody ever did: epoch 0, which the first acquisition raises to 1.
        local first = table.clone(order)
        first.seq = 1
        local created: RecordTypes.Record = {
            format = RecordFormat.FORMAT,
            data = {},
            meta = { owner = { epoch = 0, renewCount = 0 }, written = written },
            zones = { [OrdersFormat.ZONE_ORDERS] = { [orderId] = first } },
        }
        return "Added", created
    end
    local record, problem = readRecord(value)
    if record == nil then
        return if problem == "NewerData" then "NewerData" else "Corrupt", nil
    elseif record.meta.erased ~= nil then
        return "Erased", nil
    elseif readNumbers(record.zones[OrdersFormat.ZONE_DONE])[orderId] ~= nil then
        return "AlreadyDone", nil
    end

    local zone: { [unknown]: unknown } = {}
    local total, fromSender, highest = 0, 0, 0
    local stored: { [unknown]: unknown } = asTable(record.zones[OrdersFormat.ZONE_ORDERS]) or {}
    for storedId, storedOrder in stored do
        if storedId == orderId then
            return "AlreadyThere", nil
        end
        zone[storedId] = storedOrder
        total += 1
        local known = readOrder(storedOrder)
        if known ~= nil then
            highest = math.max(highest, known.seq)
            if known.by == order.by then
                fromSender += 1
            end
        end
    end
    if total >= limits.maxPending or fromSender >= limits.maxPerSender then
        return "Full", nil
    end
    local added = table.clone(order)
    added.seq = highest + 1
    zone[orderId] = added

    local zones = table.clone(record.zones)
    zones[OrdersFormat.ZONE_ORDERS] = zone
    local meta = table.clone(record.meta)
    meta.written = written
    return "Added", { format = record.format, data = record.data, meta = meta, zones = zones }
end

return decideOrder
