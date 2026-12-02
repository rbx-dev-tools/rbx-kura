-- Orders page: what a support tool does with the orders module, on any server.
local Kura = require("../../../../src") -- shown: local Kura = require(game:GetService("ServerStorage").Packages.Kura)
local Orders = require("../../../../modules/orders") -- shown: local Orders = require(game:GetService("ServerStorage").Packages.Orders)

--- page
type Coins = { balance: number }

return function(store: Kura.Store, coins: Kura.Slice<Coins>)
    -- Takes back what a refunded pack gave, down to zero: the coins may be spent already.
    local refundPack = coins.operation({
        name = "Shop.refundPack",
        category = "Refund",
        run = function(data, amount: number)
            return { balance = math.max(data.balance - amount, 0) }, nil
        end,
    })
    local orders = Orders.create(store) -- before the first load

    -- Each call yields, and answers a Result.
    local function refund(userId: number, purchaseId: string, coinsGiven: number)
        -- `purchaseId`: the PurchaseId the receipts module granted. `args` is checked against the operation.
        return orders.refundAsync(userId, purchaseId, refundPack, coinsGiven, { by = "refunds" })
    end
    local function hold(userId: number, ticket: string, note: string)
        return orders.holdAsync(userId, ticket, { by = "support", note = note })
    end
    local function lift(userId: number, ticket: string)
        return orders.liftAsync(userId, ticket, { by = "support" })
    end
    -- What the key holds: what waits, what the owner refused and why, and the hold.
    local function review(userId: number): { string }
        local listed = orders.listAsync(userId)
        if not listed.ok then
            return { `unreadable: {listed.reason}` }
        end
        local lines: { string } = {}
        for id, order in listed.value.pending do
            table.insert(lines, `pending {id}: {order.kind} by {order.by}`)
        end
        for id, refused in listed.value.refused do
            table.insert(lines, `refused {id}: {refused.reason}`)
        end
        local held = listed.value.hold
        if held ~= nil then
            table.insert(lines, `held by {held.order}`)
        end
        table.sort(lines)
        return lines
    end
    return { refund = refund, hold = hold, lift = lift, review = review }
end
