-- The orders of a stored `meta.orders` zone, by id, in a new table. An entry this build cannot read
-- is left out here, and kept in the key by the merge: another build may know it.
local Kura = require("./roblox_packages/Kura")
local OrdersTypes = require("./OrdersTypes")
local readOrder = require("./readOrder")
local asTable = Kura.internal.asTable

local function readOrders(zone: unknown): { [string]: OrdersTypes.SupportOrder }
    local orders: { [string]: OrdersTypes.SupportOrder } = {}
    local stored: { [unknown]: unknown } = asTable(zone) or {}
    for id, value in stored do
        local order = readOrder(value)
        if type(id) == "string" and order ~= nil then
            orders[id] = order
        end
    end
    return orders
end

return readOrders
