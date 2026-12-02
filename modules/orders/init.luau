-- The orders module of Kura, a package of its own (docs/installation.md).
-- Admin and support orders on a record held anywhere or by nobody, applied once by its
-- owner, a hold on value, and refunds (T3, X4, T6).
-- A game installs it only if it wants it, and turns it on with `create`, given the instance of
-- the core, before any player is loaded:
--
--   local Orders = require(ServerStorage.Packages.Orders)
--   local orders = Orders.create(store)
--
-- Every type of `OrdersTypes.luau` is named through this entry. The module reaches the core only
-- through the entry of Kura, as a third-party plug-in would (design 11.1).
local OrdersTypes = require("@self/OrdersTypes")
local createOrders = require("@self/createOrders")

export type OrderKind = OrdersTypes.OrderKind
export type OrderRequest = OrdersTypes.OrderRequest
export type SupportOrder = OrdersTypes.SupportOrder
export type RefusedOrder = OrdersTypes.RefusedOrder
export type Hold = OrdersTypes.Hold
export type OrdersView = OrdersTypes.OrdersView
export type Refund = OrdersTypes.Refund
export type Limits = OrdersTypes.Limits
export type Config = OrdersTypes.Config
export type PlaceDecision = OrdersTypes.PlaceDecision
export type PlaceSeen = OrdersTypes.PlaceSeen
export type ApplyOutcome = OrdersTypes.ApplyOutcome
export type State = OrdersTypes.State
export type Sender = OrdersTypes.Sender
export type Orders = OrdersTypes.Orders

return table.freeze({
    -- Admin and support orders on a record held anywhere or by nobody, applied once by its
    -- owner, a hold on value, and refunds (T3, X4, T6).
    create = createOrders,
})
