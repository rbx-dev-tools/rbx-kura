-- Trades page: what stays the same from one version of a game to the next while a record may hold
-- a trade in the middle: the operations its steps name, and where the decisions are kept.
local Kura = require("../../../../src")
local Transactions = require("../../../../modules/transactions") -- shown: local Transactions = require(game:GetService("ServerStorage").Packages.Transactions)

type Bag = { coins: number, swords: { [string]: boolean } }

return function(store: Kura.Store)
    local bag = store.slice<<Bag>>({ key = "bag", default = { coins = 0, swords = {} } })
    --- page
    --- piece steps
    -- Version 2 adds a discount to "Bag.buy". A record left in the middle of a trade by version 1
    -- holds the step "Bag.buy" with { sword, price } and runs it at its next load: the name stays,
    -- and a deal with no discount is still taken.
    local buy = bag.operation({
        name = "Bag.buy", -- never renamed, never removed
        run = function(data, deal: { sword: string, price: number, discount: number? }): (Bag?, string?)
            local price = deal.price - (deal.discount or 0) -- no discount in a step of version 1
            if data.coins < price then
                return nil, "NotEnough"
            end
            data.coins -= price
            data.swords[deal.sword] = true
            return data, nil
        end,
    })
    --- end piece

    --- piece decisions
    -- The decisions of version 2 go where those of version 1 went, always.
    local transactions = Transactions.create(store, { storeName = "TradeDecisions" })
    --- end piece
    --- end

    return { bag = bag, buy = buy, transactions = transactions }
end
