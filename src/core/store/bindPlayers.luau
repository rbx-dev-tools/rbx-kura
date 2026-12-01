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
--
-- Two edges of a teleport are handled here, because only this file knows who is present:
--
--   `TeleportInitFailed`   the player was sent and never left: their record, released for the
--                          teleport, is loaded again for the same visit, unless a session is
--                          already held or on its way
--   a late reload          a player who leaves while the library loads their record again (the
--                          teleport raised, or its write landed behind an unknown outcome) has
--                          no session to release yet: the visit is remembered for the time a load
--                          may take, and the session that load announces is released at once
local PlayerDataTypes = require("../../PlayerDataTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SessionFormat = require("../session/SessionFormat")
local StoreTypes = require("./StoreTypes")

-- One visit of a player: whether it ended, the session it holds, and whether a load is running.
type Visit = { gone: boolean, session: PlayerDataTypes.Session?, loading: boolean }

local function bindPlayers(
    playerData: PlayerDataTypes.PlayerData,
    services: ServiceTypes.Services,
    messages: StoreTypes.PlayerMessages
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
    -- The visits that ended while the session they held was already over: the library may be
    -- loading that record again, for nobody.
    local departed: { [number]: Visit } = {}

    local function load(userId: number, visit: Visit)
        visit.loading = true
        local result = playerData.loadAsync(userId, function(): boolean
            return visit.gone
        end)
        visit.loading = false
        if result.ok then
            visit.session = result.value
            if visit.gone then
                playerData.releaseAsync(result.value)
            end
        elseif not visit.gone then
            players.kick(userId, messages.loadFailed)
        end
    end

    local stopLoaded = playerData.signals.loaded.connect(function(id: PlayerDataTypes.Id)
        if type(id) ~= "number" then
            return
        end
        local userId: number = id
        local visit = visits[userId]
        if visit ~= nil and not visit.gone then
            visit.session = playerData.sessionOf(userId)
        elseif visit == nil and departed[userId] ~= nil then
            -- Loaded again for a player who left meanwhile: nobody else will ever release it.
            departed[userId] = nil
            local orphan = playerData.sessionOf(userId)
            if orphan ~= nil then
                services.report.count("players.reloadReleased", 1)
                services.tasks.spawn(function()
                    playerData.releaseAsync(orphan)
                end)
            end
        end
    end)
    local stopObserving = players.observe(function(userId: number, left: (onLeft: () -> ()) -> ())
        local visit: Visit = { gone = false, session = nil, loading = false }
        visits[userId] = visit
        -- A reload still on its way belongs to this visit now: `loaded` gives it the session.
        departed[userId] = nil
        left(function()
            visit.gone = true
            if visits[userId] == visit then
                visits[userId] = nil
            end
            local loaded = visit.session
            if loaded == nil then
                return
            end
            if visits[userId] == nil and playerData.sessionOf(userId) ~= loaded then
                -- That session ended before the player left. A load gives up within
                -- `LOAD_TIMEOUT_SECONDS`, so the visit is forgotten after it.
                departed[userId] = visit
                services.tasks.delay(SessionFormat.LOAD_TIMEOUT_SECONDS, function()
                    if departed[userId] == visit then
                        departed[userId] = nil
                    end
                end)
            end
            playerData.releaseAsync(loaded)
        end)
        services.tasks.spawn(function()
            load(userId, visit)
        end)
    end)
    local listenFailed = players.teleportFailed
    local stopFailed = if listenFailed == nil
        then nil
        else listenFailed(function(userId: number)
            local visit = visits[userId]
            if visit ~= nil and not visit.gone and not visit.loading and playerData.sessionOf(userId) == nil then
                services.report.count("players.teleportFailedReload", 1)
                services.tasks.spawn(function()
                    load(userId, visit)
                end)
            end
        end)
    return function()
        stopLost()
        stopLoaded()
        stopObserving()
        if stopFailed ~= nil then
            stopFailed()
        end
    end
end

return bindPlayers
