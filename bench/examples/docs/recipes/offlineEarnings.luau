-- Recipes page: coins for the time a player was away.
local PlayerData = require("../../../../src")

--- page
local PER_SECOND, MAX_AWAY_SECONDS = 1, 8 * 3600

-- Call it before any player is loaded.
return function(playerData: PlayerData.PlayerData, earn: PlayerData.Operation<number, number>)
    -- At each load, the time away the data store service measured is paid, once per session.
    return playerData.observe(function(userId)
        local info = playerData.info(userId)
        local away = if info ~= nil then info.awaySeconds else nil
        -- Nil on a first visit, or when the record cannot say: nothing is guessed.
        if away ~= nil then
            playerData.apply(userId, earn, math.floor(math.min(away, MAX_AWAY_SECONDS) * PER_SECOND))
        end
        return nil
    end)
end
