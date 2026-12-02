-- Places an order in a record's key from outside the game, through Open Cloud (design 33.1): what
-- `orders.place` does in a server, for a tool that has no server (a support bot, a web service).
-- Yields. The same answers as `orders.place`: ok, "Duplicate" when the id is in the record
-- already, pending or done (a retry of a call that failed lands there, so it counts as placed),
-- "TooMany", "TooLarge", "Invalid", "Erased", "Corrupt", "NewerData", "SaveFailed" (try again with
-- the same id).
--
--   local result = placeCloudOrder(call, { kind = "apply", by = "support", operation = "Admin.giveCoins", args = 100 }, "ticket-4521")
local CloudOrderTypes = require("./CloudOrderTypes")
local OrdersTypes = require("../../src/modules/orders/OrdersTypes")
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local buildOrder = require("../../src/modules/orders/buildOrder")
local sendCloudOrder = require("./sendCloudOrder")

local function placeCloudOrder(
    call: CloudOrderTypes.CloudCall,
    request: OrdersTypes.OrderRequest,
    orderId: string
): PlayerDataTypes.Result<nil>
    return sendCloudOrder(call, orderId, buildOrder(request, nil, 1))
end

return placeCloudOrder
