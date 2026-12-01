-- Recipes page: a reward a player may claim once a day.
local PlayerData = require("../../../../src")

--- page
return function(playerData: PlayerData.PlayerData, earn: PlayerData.Operation<number, number>)
    local daily = playerData.slice({ key = "daily", default = { lastDay = 0 } })
    -- The day is an argument: an operation never reads a clock.
    local claim = daily.operation({
        name = "Daily.claim",
        run = function(data, today: number): ({ lastDay: number }?, string?)
            if data.lastDay >= today then
                return nil, "AlreadyClaimed"
            end
            return { lastDay = today }, nil
        end,
    })
    -- In a game, `unixSeconds` is `os.time()`.
    return function(userId: number, unixSeconds: number): PlayerData.Result<{ unknown }>
        -- All or nothing: the day is marked and the coins arrive, or neither happens.
        return playerData.applyAll({
            playerData.step(userId, claim, unixSeconds // 86400),
            playerData.step(userId, earn, 100),
        })
    end
end
