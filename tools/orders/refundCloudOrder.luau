-- The order a refund ends as (T6), placed from outside the game through Open Cloud: what
-- `orders.refundAsync` does in a server, for the endpoint of the refund webhook. The id is
-- `refund/<purchase>`, so a refund delivered twice is one order. Yields, and answers as
-- `placeCloudOrderAsync`.
local CloudOrderTypes = require("./CloudOrderTypes")
local KuraTypes = require("../../src/KuraTypes")
local OrdersFormat = require("../../modules/orders/OrdersFormat")
local OrdersTypes = require("../../modules/orders/OrdersTypes")
local buildOrder = require("../../modules/orders/buildOrder")
local sendCloudOrder = require("./sendCloudOrder")

local function refundCloudOrderAsync(call: CloudOrderTypes.CloudCall, refund: OrdersTypes.Refund): KuraTypes.Result<nil>
    local request: OrdersTypes.OrderRequest = {
        kind = "apply",
        by = refund.by,
        operation = refund.operation,
        args = refund.args,
        note = refund.note,
    }
    return sendCloudOrder(call, OrdersFormat.REFUND_PREFIX .. refund.purchase, buildOrder(request, refund.purchase, 1))
end

return refundCloudOrderAsync
