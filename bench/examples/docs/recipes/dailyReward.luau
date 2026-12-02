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
    return function(userId: number): PlayerData.Result<{ unknown }>
        -- "Now" is a stamp of the data store service, never `os.time()`: the stamp of this load.
        local info = playerData.info(userId)
        local now = if info ~= nil then info.loaded or info.updated else nil
        if now == nil then
            return { ok = false, reason = "NotLoaded", detail = "the record has no stamp yet" }
        end
        -- All or nothing: the day is marked and the coins arrive, or neither happens.
        return playerData.applyAll({
            playerData.step(userId, claim, now // 86400),
            playerData.step(userId, earn, 100),
        })
    end
end
