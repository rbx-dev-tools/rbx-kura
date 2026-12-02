-- Home page: an instance, a slice, a named operation and a call, as a server script writes them.
-- `Kura` is the library as the script requires it from ServerStorage; the spec hands one
-- that runs on the memory world.
local TutorialTypes = require("../tutorial/TutorialTypes")

return function(Kura: TutorialTypes.Library, player: { UserId: number })
    --- page
    local store = Kura.createStore({ game = "mygame", dataVersion = 1 })

    local coins = store.slice({ key = "coins", default = { balance = 0 } })

    local earn = coins.operation({
        name = "Coins.earn",
        run = function(data, amount: number)
            return { balance = data.balance + amount }, nil
        end,
    })

    store.loadAsync(player.UserId) -- in a game, `bindPlayers` loads each player who joins
    store.apply(player.UserId, earn, 10)
    --- end
    return store, coins
end
