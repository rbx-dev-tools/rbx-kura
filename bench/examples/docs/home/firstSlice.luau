-- Home page: a slice, a read and an update.
local PlayerData = require("../../../../src")

return function(playerData: PlayerData.PlayerData, userId: number)
    --- page
    local coins = playerData.slice({ key = "coins", default = { balance = 0 } })
    playerData.loadAsync(userId) -- in a game, `bindPlayers` loads each player who arrives

    local held = playerData.read(userId, coins) -- never yields; nil when the player is not loaded
    coins.update(userId, function(data) -- written by the next save
        return { balance = data.balance + 10 }
    end)
    --- end
    return held, coins
end
