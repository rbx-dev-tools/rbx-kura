-- The refused orders of a stored `ordersRefused` zone, by id, in a new table. Anything this build
-- cannot read is left out.
local OrdersTypes = require("./OrdersTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local asTable = require("../../libraries/asTable")
local readOrder = require("./readOrder")

local function readRefused(zone: unknown): { [string]: OrdersTypes.RefusedOrder }
    local refused: { [string]: OrdersTypes.RefusedOrder } = {}
    local stored: { [unknown]: unknown } = asTable(zone) or {}
    for id, value in stored do
        local fields = asTable(value)
        if type(id) == "string" and fields ~= nil then
            local order, reason, number = readOrder(fields.order), fields.reason, fields.number
            if order ~= nil and type(reason) == "string" and type(number) == "number" then
                -- The reason was written by a build of this library from its own union. One a
                -- newer build added is still a reason, shown as it is: Luau cannot check a
                -- stored string against the union.
                refused[id] = { order = order, reason = reason :: PlayerDataTypes.Reason, number = number }
            end
        end
    end
    return refused
end

return readRefused
