-- Why an order cannot be placed whatever the record holds, or nil (design 33.1): an id or a sender
-- that is empty, an "apply" with no operation, arguments a data store does not take back unchanged
-- ("Invalid"), or an order over its size bound ("TooLarge"). Pure, checked before any request.
local OrdersTypes = require("./OrdersTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local isStorable = require("../../libraries/isStorable")
local measureBytes = require("../../libraries/measureBytes")

local function checkOrder(
    order: OrdersTypes.SupportOrder,
    orderId: string,
    limits: OrdersTypes.Limits,
    encodeJson: ((value: unknown) -> string)?
): (PlayerDataTypes.Reason?, string?)
    if orderId == "" then
        return "Invalid", "the order id is empty"
    elseif order.by == "" then
        return "Invalid", "the order names no sender (`by`)"
    elseif order.kind == "apply" and (order.operation == nil or order.operation == "") then
        return "Invalid", "an apply order names no operation"
    elseif order.purchase == "" then
        return "Invalid", "the refund names no purchase"
    end
    local storable, problem = isStorable({ [orderId] = order }, { refuseBuffers = true })
    if not storable then
        return "Invalid", problem
    end
    local bytes = measureBytes(order, encodeJson)
    if bytes > limits.maxBytes then
        return "TooLarge", `the order takes {bytes} bytes, over {limits.maxBytes}`
    end
    return nil, nil
end

return checkOrder
