-- The order a refund ends as (T6), placed from outside the game through Open Cloud: what
-- `orders.refund` does in a server, for the endpoint of the refund webhook. The id is
-- `refund/<purchase>`, so a refund delivered twice is one order. Yields, and answers as
-- `placeCloudOrder`.
local CloudOrderTypes = require("./CloudOrderTypes")
local OrdersFormat = require("../../src/modules/orders/OrdersFormat")
local OrdersTypes = require("../../src/modules/orders/OrdersTypes")
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local buildOrder = require("../../src/modules/orders/buildOrder")
local sendCloudOrder = require("./sendCloudOrder")

local function refundCloudOrder(
    call: CloudOrderTypes.CloudCall,
    refund: OrdersTypes.Refund
): PlayerDataTypes.Result<nil>
    local request: OrdersTypes.OrderRequest = {
        kind = "apply",
        by = refund.by,
        operation = refund.operation,
        args = refund.args,
        note = refund.note,
    }
    return sendCloudOrder(call, OrdersFormat.REFUND_PREFIX .. refund.purchase, buildOrder(request, refund.purchase, 1))
end

return refundCloudOrder
