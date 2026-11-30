-- The default link between the players of a server and the sessions of an instance: a player who
-- arrives is loaded, a player who leaves is released, and a player whose load failed or whose
-- session was lost is sent away with a message (requirements E5, P4). A game that wants another
-- policy calls `loadAsync` and `releaseAsync` itself.
--
-- The state is kept by user id and by visit, never by a Player object: the release of a visit
-- takes the session that visit loaded, so the handler of an old visit cannot release a new one.
local PlayerDataTypes = require("../../PlayerDataTypes")
local ServiceTypes = require("../services/ServiceTypes")

export type Messages = {
    -- Shown to a player whose data could not be loaded.
    loadFailed: string,
    -- Shown to a player whose session was taken by another server.
    sessionLost: string,
}

local function bindPlayers(
    playerData: PlayerDataTypes.PlayerData,
    services: ServiceTypes.Services,
    messages: Messages
): PlayerDataTypes.Cleanup
    local players = services.players
    if players == nil then
        error("bindPlayers needs the players port of the services", 0)
    end
    local stopLost = playerData.signals.sessionLost.connect(function(id: PlayerDataTypes.Id)
        if type(id) == "number" then
            players.kick(id, messages.sessionLost)
        end
    end)
    local stopObserving = players.observe(function(userId: number, left: (onLeft: () -> ()) -> ())
        local gone = false
        local session: PlayerDataTypes.Session? = nil
        left(function()
            gone = true
            local loaded = session
            if loaded ~= nil then
                playerData.releaseAsync(loaded)
            end
        end)
        services.tasks.spawn(function()
            local result = playerData.loadAsync(userId, function(): boolean
                return gone
            end)
            if result.ok then
                session = result.value
                if gone then
                    playerData.releaseAsync(result.value)
                end
            elseif not gone then
                players.kick(userId, messages.loadFailed)
            end
        end)
    end)
    return function()
        stopLost()
        stopObserving()
    end
end

return bindPlayers
