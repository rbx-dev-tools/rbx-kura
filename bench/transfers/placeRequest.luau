-- Places an order described by the name of its operation through the typed calls of the orders
-- module (`apply`, `hold`, `lift`), as the specs describe their orders: an operation a build may
-- not know, arguments a data store refuses. Yields.
local OrdersTypes = require("../../src/modules/orders/OrdersTypes")
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local namedOperation = require("./namedOperation")

local function placeRequest(
    orders: OrdersTypes.Orders,
    id: PlayerDataTypes.Id,
    request: OrdersTypes.OrderRequest,
    orderId: string
): PlayerDataTypes.Result<nil>
    local from: OrdersTypes.Sender = { by = request.by, note = request.note }
    if request.kind == "hold" then
        return orders.hold(id, orderId, from)
    elseif request.kind == "lift" then
        return orders.lift(id, orderId, from)
    end
    return orders.apply(id, orderId, namedOperation(request.operation or ""), request.args, from)
end

return placeRequest
