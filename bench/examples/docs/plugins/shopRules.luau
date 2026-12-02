-- Writing a plug-in, level 1: rules of a game on the two public hooks, `allow` and `applied`.
local Kura = require("../../../../src")

--- page
type Coins = { balance: number }

-- Before any player is loaded. `log` is where your game writes its lines.
return function(store: Kura.Store, log: (line: string) -> ())
    local coins = store.slice<<Coins>>({
        key = "coins",
        default = { balance = 0 },
        valuables = {
            coins = function(data)
                return data.balance
            end,
        },
    })
    local buy = coins.operation({
        name = "Shop.buy",
        run = function(data, price: number): (Coins?, string?)
            if data.balance < price then
                return nil, "NotEnough"
            end
            return { balance = data.balance - price }, nil
        end,
    })

    --- piece rules
    -- A switch of your game: while it is false, the shop sells nothing.
    local shop = { open = true }

    -- Asked before every operation and every plain update of the store.
    store.allow(function(request)
        if request.operation == "Shop.buy" and not shop.open then
            return "Closed"
        end
        return nil
    end)

    -- Asked only about the coins: every change of the coins goes through a named operation.
    coins.allow(function(request)
        if request.operation == nil then
            return "Refused"
        end
        return nil
    end)

    -- After every operation that changed something.
    store.signals.applied.connect(function(event)
        local moved = event.deltas.coins
        if moved ~= nil then
            log(`{event.operation}: {moved} coins for {event.id}, {event.balances.coins} left`)
        end
    end)
    --- end piece

    return { coins = coins, buy = buy, shop = shop }
end
