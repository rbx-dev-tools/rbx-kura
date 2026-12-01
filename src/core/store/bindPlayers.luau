-- The default link between the players of a server and the sessions of an instance: a player who
-- arrives is loaded, a player who leaves is released, and a player whose load failed or whose
-- session was lost is sent away with a message (requirements E5, P4). A game that wants another
-- policy calls `loadAsync` and `releaseAsync` itself, after `checkManifestAsync`. Yields while
-- the manifest of store names is checked (N5).
--
-- The state is kept by user id and by visit, never by a Player object: the release of a visit
-- takes the session that visit holds, so the handler of an old visit cannot release a new one.
-- A visit holds the session it loaded, or the one the library loaded again for it after a
-- teleport that did not happen (requirement E9), which `loaded` announces.
local PlayerDataTypes = require("../../PlayerDataTypes")
local ServiceTypes = require("../services/ServiceTypes")

export type Messages = {
    -- Shown to a player whose data could not be loaded.
    loadFailed: string,
    -- Shown to a player whose session was taken by another server.
    sessionLost: string,
}

-- One visit of a player: whether it ended, and the session it holds.
type Visit = { gone: boolean, session: PlayerDataTypes.Session? }

local function bindPlayers(
    playerData: PlayerDataTypes.PlayerData,
    services: ServiceTypes.Services,
    messages: Messages
): PlayerDataTypes.Cleanup
    local players = services.players
    if players == nil then
        error("bindPlayers needs the players port of the services", 0)
    end
    -- The start fails before any player is loaded when the store names changed in production
    -- and the configuration does not state the reset (N5).
    local manifest = playerData.checkManifestAsync()
    if manifest.outcome == "Refused" then
        error("the store names changed and acknowledgedReset does not state the reset (N5): no player is loaded", 0)
    end
    local stopLost = playerData.signals.sessionLost.connect(function(id: PlayerDataTypes.Id)
        if type(id) == "number" then
            players.kick(id, messages.sessionLost)
        end
    end)
    -- The visit of each player present, by user id.
    local visits: { [number]: Visit } = {}
    local stopLoaded = playerData.signals.loaded.connect(function(id: PlayerDataTypes.Id)
        local visit = if type(id) == "number" then visits[id] else nil
        if visit ~= nil and not visit.gone then
            visit.session = playerData.sessionOf(id)
        end
    end)
    local stopObserving = players.observe(function(userId: number, left: (onLeft: () -> ()) -> ())
        local visit: Visit = { gone = false, session = nil }
        visits[userId] = visit
        left(function()
            visit.gone = true
            if visits[userId] == visit then
                visits[userId] = nil
            end
            local loaded = visit.session
            if loaded ~= nil then
                playerData.releaseAsync(loaded)
            end
        end)
        services.tasks.spawn(function()
            local result = playerData.loadAsync(userId, function(): boolean
                return visit.gone
            end)
            if result.ok then
                visit.session = result.value
                if visit.gone then
                    playerData.releaseAsync(result.value)
                end
            elseif not visit.gone then
                players.kick(userId, messages.loadFailed)
            end
        end)
    end)
    return function()
        stopLost()
        stopLoaded()
        stopObserving()
    end
end

return bindPlayers
