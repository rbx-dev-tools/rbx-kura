-- Builds the orders module on an instance of the core (design 33.1): registers its plug-in and
-- returns its API. What an admin, a tool or a system asks of a record that may be held by another
-- server or by nobody: an operation applied once by the owner, a hold on value, a refund.
--
--   local orders = createOrders(store)
--   orders.applyAsync(userId, "ticket-4521", giveCoins, 100, { by = "support" })
--   orders.holdAsync(userId, "ticket-4522", { by = "support", note = "chargeback" })
--
-- A game without orders never calls this, and its records carry none of the zones.
local Kura = require("./roblox_packages/Kura")
local OrdersFormat = require("./OrdersFormat")
local OrdersTypes = require("./OrdersTypes")
local applyOrders = require("./applyOrders")
local buildOrder = require("./buildOrder")
local checkOrder = require("./checkOrder")
local listOrders = require("./listOrders")
local mergeOrders = require("./mergeOrders")
local placeOrder = require("./placeOrder")
local readHold = require("./readHold")

local function createOrders(store: Kura.Store, config: OrdersTypes.Config?): OrdersTypes.Orders
    local host = Kura.internal.hostOf(store)
    local state: OrdersTypes.State = {
        host = host,
        limits = {
            maxPending = (config and config.maxPending) or OrdersFormat.ORDERS_MAX_PENDING,
            maxPerSender = (config and config.maxPerSender) or OrdersFormat.ORDERS_MAX_PER_SENDER,
            maxBytes = (config and config.maxBytes) or OrdersFormat.ORDER_MAX_BYTES,
        },
        applying = {},
    }

    host.register({
        name = OrdersFormat.PLUGIN_NAME,
        movesValue = true,
        zones = {
            OrdersFormat.ZONE_ORDERS,
            OrdersFormat.ZONE_DONE,
            OrdersFormat.ZONE_REFUSED,
            OrdersFormat.ZONE_HOLD,
        },
        merge = mergeOrders,
        afterSave = function(
            session: Kura.Session,
            outcome: Kura.SaveOutcome,
            seen: { [string]: unknown },
            _: Kura.SaveContext
        )
            -- Only a `Saved` write read the key itself: a cancel may have looked at the cache.
            if outcome == "Saved" and host.isHeld(session) then
                applyOrders(state, session, seen[OrdersFormat.ZONE_ORDERS])
            end
        end,
        resolveOnLoad = function(session: Kura.Session, seen: { [string]: unknown }): boolean
            applyOrders(state, session, seen[OrdersFormat.ZONE_ORDERS])
            return true
        end,
        -- A hold stops value moving out of the record, and nothing else (design 33.1): support's
        -- own orders go through it, since support is who holds.
        moveBlocked = function(session: Kura.Session, _: string?): Kura.BlockReason?
            if state.applying[session] or not host.isHeld(session) then
                return nil
            end
            return if readHold(host.zone(session, OrdersFormat.ZONE_HOLD)) ~= nil then "OnHold" else nil
        end,
    })

    local function place(id: Kura.Id, order: OrdersTypes.SupportOrder, orderId: string): Kura.Result<nil>
        local encode = host.services.json
        local reason: Kura.Reason?, detail: string? =
            checkOrder(order, orderId, state.limits, if encode then encode.encode else nil)
        if reason ~= nil then
            return { ok = false, reason = reason, detail = detail }
        end
        local badTarget = host.checkTarget(id)
        if badTarget ~= nil then
            return { ok = false, reason = "Invalid", detail = badTarget }
        end
        local where = host.locate(host.recordOf(id))
        if where == nil then
            return { ok = false, reason = "Invalid", detail = "the id names no record" }
        end
        return placeOrder(host.services, where, orderId, order, state.limits)
    end

    -- An order of a kind with no operation.
    local function plain(kind: OrdersTypes.OrderKind, from: OrdersTypes.Sender): OrdersTypes.OrderRequest
        return { kind = kind, by = from.by, note = from.note }
    end

    return {
        applyAsync = function<A, R>(
            id: Kura.Id,
            orderId: string,
            operation: Kura.Operation<A, R>,
            args: A,
            from: OrdersTypes.Sender
        ): Kura.Result<nil>
            local request: OrdersTypes.OrderRequest =
                { kind = "apply", by = from.by, operation = operation.name, args = args, note = from.note }
            return place(id, buildOrder(request, nil, 1), orderId)
        end,
        holdAsync = function(id: Kura.Id, orderId: string, from: OrdersTypes.Sender): Kura.Result<nil>
            return place(id, buildOrder(plain("hold", from), nil, 1), orderId)
        end,
        liftAsync = function(id: Kura.Id, orderId: string, from: OrdersTypes.Sender): Kura.Result<nil>
            return place(id, buildOrder(plain("lift", from), nil, 1), orderId)
        end,
        refundAsync = function<A, R>(
            id: Kura.Id,
            purchase: string,
            operation: Kura.Operation<A, R>,
            args: A,
            from: OrdersTypes.Sender
        ): Kura.Result<nil>
            local request: OrdersTypes.OrderRequest =
                { kind = "apply", by = from.by, operation = operation.name, args = args, note = from.note }
            return place(id, buildOrder(request, purchase, 1), OrdersFormat.REFUND_PREFIX .. purchase)
        end,
        listAsync = function(id: Kura.Id): Kura.Result<OrdersTypes.OrdersView>
            local badTarget = host.checkTarget(id)
            if badTarget ~= nil then
                return { ok = false, reason = "Invalid", detail = badTarget }
            end
            local where = host.locate(host.recordOf(id))
            if where == nil then
                return { ok = false, reason = "Invalid", detail = "the id names no record" }
            end
            return listOrders(host.services, where)
        end,
    }
end

return createOrders
