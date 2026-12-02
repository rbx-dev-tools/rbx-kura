-- The refused orders of a stored `ordersRefused` zone, by id, in a new table. Anything this build
-- cannot read is left out.
local KuraTypes = require("../../KuraTypes")
local OrdersTypes = require("./OrdersTypes")
local asTable = require("../../libraries/asTable")

local function readKind(value: unknown): OrdersTypes.OrderKind?
    if value == "apply" then
        return "apply"
    elseif value == "hold" then
        return "hold"
    elseif value == "lift" then
        return "lift"
    end
    return nil
end

local function readRefused(zone: unknown): { [string]: OrdersTypes.RefusedOrder }
    local refused: { [string]: OrdersTypes.RefusedOrder } = {}
    local stored: { [unknown]: unknown } = asTable(zone) or {}
    for id, value in stored do
        local fields = asTable(value)
        if type(id) == "string" and fields ~= nil then
            local kind: OrdersTypes.OrderKind? = readKind(fields.kind)
            local by, operation, reason, at, number =
                fields.by, fields.operation, fields.reason, fields.at, fields.number
            if
                kind ~= nil
                and type(by) == "string"
                and (operation == nil or type(operation) == "string")
                and type(reason) == "string"
                and type(at) == "number"
                and type(number) == "number"
            then
                refused[id] = {
                    kind = kind,
                    by = by,
                    operation = if type(operation) == "string" then operation else nil,
                    -- The reason was written by a build of this library from its own union. One
                    -- a newer build added is still a reason, shown as it is: Luau cannot check a
                    -- stored string against the union.
                    reason = reason :: KuraTypes.Reason,
                    at = at,
                    number = number,
                }
            end
        end
    end
    return refused
end

return readRefused
