-- The orders that wait in a record of the core (design 33.1), by id: those of the zone `orders`
-- the owner has not counted done yet. A credit or a refund among them is value in transit
-- (`readCoreTransit`), and a lift among them may already be applied in the owner's memory
-- (`readCoreStored`).
local OrdersFormat = require("../../src/modules/orders/OrdersFormat")
local OrdersTypes = require("../../src/modules/orders/OrdersTypes")
local readNumbers = require("../../src/libraries/readNumbers")
local readOrders = require("../../src/modules/orders/readOrders")

local function readCoreOrders(zones: { [string]: unknown }): { [string]: OrdersTypes.SupportOrder }
    local done = readNumbers(zones[OrdersFormat.ZONE_DONE])
    local waiting: { [string]: OrdersTypes.SupportOrder } = {}
    for id, order in readOrders(zones[OrdersFormat.ZONE_ORDERS]) do
        if done[id] == nil then
            waiting[id] = order
        end
    end
    return waiting
end

return readCoreOrders
