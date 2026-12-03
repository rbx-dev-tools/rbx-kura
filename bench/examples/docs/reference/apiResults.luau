-- API reference page, results: what a call that can be refused answers, and how a game reads it.
local Kura = require("../../../../src")

type Coins = { balance: number }

return function(store: Kura.Store, userId: number): Kura.ApplyResult<string?, Coins>
    local coins = store.slice<<Coins>>({ key = "coins", default = { balance = 20 } })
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
    store.loadAsync(userId)
    --- page
    local spent = store.apply(userId, spend, 50)
    if spent.ok then
        print("left:", spent.data.balance)
    elseif spent.reason == "Refused" then
        print("refused:", spent.detail) -- what `run` returned with nil: "NotEnough"
    else
        print("not now:", spent.reason) -- "NotLoaded", "NotConfirmed"...
    end
    --- end
    return spent
end
