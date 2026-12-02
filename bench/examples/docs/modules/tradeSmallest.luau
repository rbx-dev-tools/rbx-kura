-- Trades page: the smallest trade, a sword sold for coins between two players of one server.
local Kura = require("../../../../src")
local Transactions = require("../../../../modules/transactions") -- shown: local Transactions = require(game:GetService("ServerStorage").Packages.Transactions)

return function(store: Kura.Store)
    --- page
    type Bag = { coins: number, swords: { [string]: boolean } }

    local transactions = Transactions.create(store) -- before any player is loaded
    local bag = store.slice<<Bag>>({ key = "bag", default = { coins = 0, swords = {} } })

    -- The seller gives the sword and gets the coins; refuses a sword they do not have.
    local sell = bag.operation({
        name = "Bag.sell",
        run = function(data, deal: { sword: string, price: number }): (Bag?, string?)
            if not data.swords[deal.sword] then
                return nil, "NotOwned"
            end
            data.swords[deal.sword] = nil
            data.coins += deal.price
            return data, nil
        end,
    })
    -- The buyer gets the sword and pays; refuses when they cannot pay.
    local buy = bag.operation({
        name = "Bag.buy",
        run = function(data, deal: { sword: string, price: number }): (Bag?, string?)
            if data.coins < deal.price then
                return nil, "NotEnough"
            end
            data.coins -= deal.price
            data.swords[deal.sword] = true
            return data, nil
        end,
    })

    -- Never yields. Both steps happen, or neither does.
    local function trade(sellerId: number, buyerId: number, sword: string, price: number): Kura.Pending<nil>
        local deal = { sword = sword, price = price }
        return transactions.transact({
            transactions.step(sellerId, sell, deal),
            transactions.step(buyerId, buy, deal),
        })
    end
    --- end

    return { bag = bag, trade = trade, transactions = transactions }
end
