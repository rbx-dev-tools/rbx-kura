-- Narrows a stored value of unknown shape to a SupportOrder, or nil. Nothing here assumes the
-- order was written by this build: `meta.orders` is a zone tools and other servers write.
local Kura = require("./roblox_packages/Kura")
local OrdersTypes = require("./OrdersTypes")
local asTable = Kura.internal.asTable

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

local function optionalText(value: unknown): (boolean, string?)
    if value == nil then
        return true, nil
    elseif type(value) == "string" then
        return true, value
    end
    return false, nil
end

local function readOrder(value: unknown): OrdersTypes.SupportOrder?
    local fields = asTable(value)
    if fields == nil then
        return nil
    end
    local kind: OrdersTypes.OrderKind? = readKind(fields.kind)
    local by, seq = fields.by, fields.seq
    if kind == nil or type(by) ~= "string" or type(seq) ~= "number" or seq % 1 ~= 0 or seq < 1 then
        return nil
    end
    local okOperation, operation = optionalText(fields.operation)
    local okNote, note = optionalText(fields.note)
    local okPurchase, purchase = optionalText(fields.purchase)
    if not (okOperation and okNote and okPurchase) or (kind == "apply" and operation == nil) then
        return nil
    end
    return {
        kind = kind,
        by = by,
        operation = operation,
        args = fields.args,
        note = note,
        purchase = purchase,
        seq = seq,
    }
end

return readOrder
