-- What the key holds of a record's orders, for a tool (design 33.1): the pending orders, the
-- refused ones with their reason, and the hold. Yields: one fresh read, never the cache of this
-- server, so a tool sees what the owner wrote last. An order whose id is done is not pending,
-- even while it waits in the zone for the owner's next write.
local NamingTypes = require("../../core/naming/NamingTypes")
local OrdersFormat = require("./OrdersFormat")
local OrdersTypes = require("./OrdersTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local ServiceTypes = require("../../core/services/ServiceTypes")
local readHold = require("./readHold")
local readNumbers = require("../../libraries/readNumbers")
local readOrders = require("./readOrders")
local readRecord = require("../../core/record/readRecord")
local readRefused = require("./readRefused")
local safeRun = require("../../libraries/safeRun")

local function listOrders(
    services: ServiceTypes.Services,
    place: NamingTypes.Name
): PlayerDataTypes.Result<OrdersTypes.OrdersView>
    local value: unknown = nil
    local failure = safeRun(function()
        value = services.dataStores.getFresh(place.store, place.key)
    end)
    if failure ~= nil then
        return { ok = false, reason = "ReadFailed", detail = failure }
    elseif value == nil then
        return { ok = true, value = { pending = {}, refused = {} } }
    end
    local record, problem = readRecord(value)
    if record == nil then
        if problem == "NewerData" then
            return { ok = false, reason = "NewerData" }
        end
        return { ok = false, reason = "Corrupt" }
    end
    local zones = record.zones
    local done = readNumbers(zones[OrdersFormat.ZONE_DONE])
    local pending: { [string]: OrdersTypes.SupportOrder } = {}
    for id, order in readOrders(zones[OrdersFormat.ZONE_ORDERS]) do
        if done[id] == nil then
            pending[id] = order
        end
    end
    return {
        ok = true,
        value = {
            pending = pending,
            refused = readRefused(zones[OrdersFormat.ZONE_REFUSED]),
            hold = readHold(zones[OrdersFormat.ZONE_HOLD]),
        },
    }
end

return listOrders
