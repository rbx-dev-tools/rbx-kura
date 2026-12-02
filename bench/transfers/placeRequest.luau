-- Places an order described by the name of its operation through the typed calls of the orders
-- module (`apply`, `hold`, `lift`), as the specs describe their orders: an operation a build may
-- not know, arguments a data store refuses. Yields.
local KuraTypes = require("../../src/KuraTypes")
local OrdersTypes = require("../../modules/orders/OrdersTypes")
local namedOperation = require("./namedOperation")

local function placeRequest(
    orders: OrdersTypes.Orders,
    id: KuraTypes.Id,
    request: OrdersTypes.OrderRequest,
    orderId: string
): KuraTypes.Result<nil>
    local from: OrdersTypes.Sender = { by = request.by, note = request.note }
    if request.kind == "hold" then
        return orders.holdAsync(id, orderId, from)
    elseif request.kind == "lift" then
        return orders.liftAsync(id, orderId, from)
    end
    return orders.applyAsync(id, orderId, namedOperation(request.operation or ""), request.args, from)
end

return placeRequest
