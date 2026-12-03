-- Home page: an instance, a slice, a named operation and a call, as a server script writes them.
-- `Kura` is the library as the script requires it from ServerStorage; the spec hands one
-- that runs on the memory world.
local TutorialTypes = require("../tutorial/TutorialTypes")

return function(Kura: TutorialTypes.Library, player: { UserId: number })
    --- page
    local store = Kura.createStore({ storeName = "mygame" })

    local coins = store.slice({ key = "coins", default = { balance = 0 } })

    local earn = coins.operation({
        name = "Coins.earn",
        run = function(data, amount: number)
            data.balance += amount
            return data, nil
        end,
    })

    store.loadAsync(player.UserId) -- in a game, `bindPlayersAsync` loads each player who joins
    local result = store.apply(player.UserId, earn, 10) -- { ok = true, data = { balance = 10 } }
    --- end
    return store, coins, result
end
