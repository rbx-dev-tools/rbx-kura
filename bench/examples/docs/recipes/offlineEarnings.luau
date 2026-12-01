-- Recipes page: coins for the time a player was away.
local PlayerData = require("../../../../src")

--- page
local PER_SECOND, MAX_AWAY_SECONDS = 1, 8 * 3600

-- Call it before any player is loaded. In a game, `now` is `os.time`.
return function(playerData: PlayerData.PlayerData, earn: PlayerData.Operation<number, number>, now: () -> number)
    local away = playerData.slice({ key = "away", default = { seenAt = 0 } })
    -- Every save stamps the time, so the stamp and the coins leave in the same write.
    away.beforeSave(function(_userId, _data)
        return { seenAt = now() }
    end)
    -- At each load, the time since the last saved stamp is paid.
    return playerData.observe(function(userId)
        local held = playerData.read(userId, away)
        if held ~= nil and held.seenAt > 0 then
            -- Two servers' clocks differ a little: never trust a negative gap.
            local seconds = math.clamp(now() - held.seenAt, 0, MAX_AWAY_SECONDS)
            playerData.apply(userId, earn, seconds * PER_SECOND)
        end
        return nil
    end)
end
