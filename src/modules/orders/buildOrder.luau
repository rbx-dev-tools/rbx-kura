-- The stored form of an order (`meta.orders`) from what a caller asked for, with its place in the
-- zone. Pure. `purchase` is set only by a refund (T6).
local OrdersTypes = require("./OrdersTypes")

local function buildOrder(request: OrdersTypes.OrderRequest, purchase: string?, seq: number): OrdersTypes.SupportOrder
    return {
        kind = request.kind,
        by = request.by,
        operation = if request.kind == "apply" then request.operation else nil,
        args = if request.kind == "apply" then request.args else nil,
        note = request.note,
        purchase = purchase,
        seq = seq,
    }
end

return buildOrder
