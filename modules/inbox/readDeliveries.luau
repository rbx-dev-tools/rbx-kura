-- The entries of a zone (`outbox`, `inbox`, `parked`) that are deliveries, by their key. What is
-- not a delivery is left out: it stays in the record, and is neither applied nor removed. `self`
-- is the record that holds the zone, `outgoing` whether the zone is its outbox (`readDelivery`).
local InboxTypes = require("./InboxTypes")
local Kura = require("./roblox_packages/Kura")
local readDelivery = require("./readDelivery")
local asTable = Kura.internal.asTable

local function readDeliveries(zone: unknown, self: string, outgoing: boolean): { [string]: InboxTypes.Delivery }
    local deliveries: { [string]: InboxTypes.Delivery } = {}
    local stored: { [unknown]: unknown } = asTable(zone) or {}
    for key, value in stored do
        local delivery = readDelivery(value, key, self, outgoing)
        if type(key) == "string" and delivery ~= nil then
            deliveries[key] = delivery
        end
    end
    return deliveries
end

return readDeliveries
