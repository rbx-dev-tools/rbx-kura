-- Recipes page: a welcome on a player's first visit, and the count of visits.
local PlayerData = require("../../../../src")

--- page
-- Call it before any player is loaded. `welcome` is the game's: a tutorial, a starter screen.
return function(playerData: PlayerData.PlayerData, welcome: (userId: number, visits: number) -> ())
    return playerData.signals.loaded.connect(function(id, isNew, sessions)
        -- `isNew` is true for the load that created the record, and for no other load.
        if isNew and type(id) == "number" then
            welcome(id, sessions)
        end
    end)
end
