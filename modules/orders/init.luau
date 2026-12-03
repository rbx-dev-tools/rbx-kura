-- The orders module of Kura, a package of its own (docs/installation.md).
-- Admin and support orders on a record held anywhere or by nobody, applied once by its
-- owner, a hold on value, and refunds (T3, X4, T6).
-- A game installs it only if it wants it, and turns it on with `create`, given the instance of
-- the core, before any player is loaded:
--
--   local Orders = require(ServerStorage.Packages.Orders)
--   local orders = Orders.create(store)
--
-- The types a game names are exported here; the module's other types are its own, outside
-- the 1.0 promise. The module reaches the core only through the entry of Kura, as a
-- third-party plug-in would (design 11.1).
local OrdersTypes = require("@self/OrdersTypes")
local createOrders = require("@self/createOrders")

export type OrderKind = OrdersTypes.OrderKind
export type SupportOrder = OrdersTypes.SupportOrder
export type RefusedOrder = OrdersTypes.RefusedOrder
export type Hold = OrdersTypes.Hold
export type OrdersView = OrdersTypes.OrdersView
export type Config = OrdersTypes.Config
export type Sender = OrdersTypes.Sender
export type Orders = OrdersTypes.Orders

return table.freeze({
    -- Admin and support orders on a record held anywhere or by nobody, applied once by its
    -- owner, a hold on value, and refunds (T3, X4, T6).
    create = createOrders,
})
