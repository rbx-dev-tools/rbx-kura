-- Places an order in a record's key from outside the game, through Open Cloud (design 33.1): what
-- `orders.applyAsync` does in a server, for a tool that has no server (a support bot, a web service).
-- Yields. The same answers as `orders.applyAsync`: ok, "Duplicate" when the id is in the record
-- already, pending or done (a retry of a call that failed lands there, so it counts as placed),
-- "TooMany", "TooLarge", "Invalid", "Erased", "Corrupt", "NewerData", "SaveFailed" (try again with
-- the same id).
--
--   local result = placeCloudOrderAsync(call, { kind = "apply", by = "support", operation = "Admin.giveCoins", args = 100 }, "ticket-4521")
local CloudOrderTypes = require("./CloudOrderTypes")
local KuraTypes = require("../../src/KuraTypes")
local OrdersTypes = require("../../modules/orders/OrdersTypes")
local buildOrder = require("../../modules/orders/buildOrder")
local sendCloudOrder = require("./sendCloudOrder")

local function placeCloudOrderAsync(
    call: CloudOrderTypes.CloudCall,
    request: OrdersTypes.OrderRequest,
    orderId: string
): KuraTypes.Result<nil>
    return sendCloudOrder(call, orderId, buildOrder(request, nil, 1))
end

return placeCloudOrderAsync
