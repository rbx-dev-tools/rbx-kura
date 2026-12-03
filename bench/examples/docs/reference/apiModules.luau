-- API reference page, the modules: how each is turned on, and the one call that shows what it is
-- for. Every module is created before any player is loaded. Each piece is shown under the heading
-- of its module; the spec runs the whole file, in this order.
local Drops = require("../../../../modules/drops")
local Gifts = require("../../../../modules/gifts")
local Inbox = require("../../../../modules/inbox")
local Kura = require("../../../../src")
local Orders = require("../../../../modules/orders")
local Receipts = require("../../../../modules/receipts")
local Shared = require("../../../../modules/shared")
local Transactions = require("../../../../modules/transactions")

type Coins = { balance: number }
type Guild = { members: { [string]: boolean } }

return function(store: Kura.Store, userId: number, friendId: number)
    local coins = store.slice<<Coins>>({
        key = "coins",
        default = { balance = 100 },
        valuables = {
            coins = function(data)
                return data.balance
            end,
        },
    })
    local earn = coins.operation({
        name = "Coins.earn",
        run = function(data, amount: number)
            data.balance += amount
            return data, nil
        end,
    })
    local spend = coins.operation({
        name = "Coins.spend",
        run = function(data, price: number): (Coins?, string?)
            if data.balance < price then
                return nil, "NotEnough"
            end
            data.balance -= price
            return data, nil
        end,
    })
    --- page
    --- piece receipts
    local receipts = Receipts.create(store)
    receipts.handle(1234567890, earn, function() -- product 1234567890 runs `earn` with 500
        return 500
    end)
    --- end piece
    --- piece inbox
    local inbox = Inbox.create(store)
    local giftCoins = inbox.transfer({ name = "Coins.gift", debit = spend, credit = earn })
    --- end piece
    --- piece gifts
    local gifts = Gifts.create(store, receipts, inbox) -- products bought for another player
    --- end piece
    --- piece drops
    local drops = Drops.create(store, inbox) -- items left on the ground, picked up once
    --- end piece
    --- piece orders
    local orders = Orders.create(store) -- on every server
    --- end piece
    --- piece shared
    local guilds = Shared.create(store, { kind = "guild", default = { members = {} } :: Guild })
    --- end piece
    --- piece transactions
    local transactions = Transactions.create(store)
    --- end piece
    --- end
    store.loadAsync(userId)
    store.loadAsync(friendId)
    --- page
    --- piece send
    local sent = inbox.send(userId, friendId, giftCoins, 5) -- 5 coins leave now, arrive exactly once
    --- end piece
    --- piece pending
    sent.settled(function(result) -- once the transfer is settled; at once if it already is
        print(sent.status(), result.ok) -- "done" true
    end)
    --- end piece
    --- piece order
    local ordered = orders.applyAsync(userId, "ticket-42", earn, 100, { by = "support", note = "lost coins" })
    --- end piece
    --- piece trade
    local traded = transactions.transact({ -- both steps, or neither
        transactions.step(userId, spend, 10),
        transactions.step(friendId, earn, 10),
    })
    --- end piece
    --- end
    return {
        sent = sent,
        ordered = ordered,
        traded = traded,
        gifts = gifts,
        drops = drops,
        guilds = guilds,
        coins = coins,
    }
end
