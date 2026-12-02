-- Recipes page: coins for the time a player was away.
local Kura = require("../../../../src")

--- page
local PER_SECOND, MAX_AWAY_SECONDS = 1, 8 * 3600

-- Call it before any player is loaded.
return function(store: Kura.Store, earn: Kura.Operation<number, number>)
    -- At each load, the time away the data store service measured is paid, once per session.
    return store.observe(function(id)
        -- World records are observed too, and their id is a string.
        if type(id) ~= "number" then
            return nil
        end
        local info = store.info(id)
        local away = if info ~= nil then info.awaySeconds else nil
        -- Nil on a first visit, or when the record cannot say: nothing is guessed.
        if away ~= nil then
            store.apply(id, earn, math.floor(math.min(away, MAX_AWAY_SECONDS) * PER_SECOND))
        end
        return nil
    end)
end
