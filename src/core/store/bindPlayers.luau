-- The default link between the players of a server and the sessions of an instance: a player who
-- arrives is loaded, a player who leaves is released, and a player whose load failed or whose
-- session was lost is sent away with a message (requirements E5, P4). A game that wants another
-- policy calls `loadAsync` and `releaseAsync` itself, after `checkManifestAsync`. Yields while
-- the manifest of store names is checked (N5).
--
-- The state is kept by user id and by visit, never by a Player object: the release of a visit
-- takes the session that visit holds, so the handler of an old visit cannot release a new one.
-- The services are the instance's own; the messages are the game's, or `StoreFormat`'s.
--
-- A visit holds the session it loaded, or the one the library loaded again for it after a
-- teleport that did not happen (requirement E9), which `loaded` announces.
--
-- One load at a time per player. A load of this file never runs beside a reload of the library
-- (`host.reloading`): it waits for that reload to answer and takes its session, so neither
-- cancels the other. A load that answers `Cancelled` was given up for another, and kicks nobody.
--
-- Two edges of a teleport are handled here, because only this file knows who is present:
--
--   `TeleportInitFailed`   the player was sent and never left: their record, released for the
--                          teleport, is loaded again for the same visit, unless a session is
--                          already held or on its way, or the result says an earlier teleport of
--                          the player is still under way (`IsTeleporting`)
--   a late reload          a player who leaves while the library loads their record again (the
--                          teleport raised, or its write landed behind an unknown outcome) has
--                          no session to release yet: the visit is remembered for the time a load
--                          may take, and the session that reload announces is released at once.
--                          A session the game loads itself meanwhile is left alone.
local PlayerDataTypes = require("../../PlayerDataTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SessionFormat = require("../session/SessionFormat")
local StoreFormat = require("./StoreFormat")
local StoreTypes = require("./StoreTypes")
local exhaustiveMatch = require("../../libraries/exhaustiveMatch")
local teleportKeepsPlayer = require("./teleportKeepsPlayer")

type Visit = StoreTypes.Visit

local function bindPlayers(
    playerData: PlayerDataTypes.PlayerData,
    given: StoreTypes.PlayerMessages?
): PlayerDataTypes.Cleanup
    -- The services the instance was made with (`createPlayerData`).
    local services: ServiceTypes.Services = playerData.host.services
    local messages: StoreTypes.PlayerMessages = given
        or { loadFailed = StoreFormat.LOAD_FAILED_MESSAGE, sessionLost = StoreFormat.SESSION_LOST_MESSAGE }
    local players = services.players
    if players == nil then
        error("bindPlayers needs the players port of the services", 0)
    end
    local host = playerData.host
    -- From here every slice is declared: one declared later raises, naming this call (A15), whether
    -- or not a player came yet. A game whose declarations cannot work together fails here in Studio.
    host.sealDeclarations("bindPlayers")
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

    -- Read through a call: the phase changes while a load yields, which a narrowing cannot see.
    local function ended(visit: Visit): boolean
        return visit.phase == "gone"
    end

    local function load(userId: number, visit: Visit)
        visit.phase = "loading"
        local waited = false
        while host.reloading(userId) and not ended(visit) do
            waited = true
            services.tasks.wait(StoreFormat.RELOAD_POLL_SECONDS)
        end
        if ended(visit) then
            return
        end
        local reloaded = if waited then playerData.sessionOf(userId) else nil
        if reloaded ~= nil then
            -- The reload of the library answered with a session: it is this visit's.
            visit.session = reloaded
            visit.phase = "present"
            return
        end
        local result = playerData.loadAsync(userId, function(): boolean
            return ended(visit)
        end)
        if ended(visit) then
            if result.ok then
                playerData.releaseAsync(result.value, "Left")
            end
            return
        end
        visit.phase = "present"
        if result.ok then
            visit.session = result.value
        elseif result.reason ~= "Cancelled" then
            -- `Cancelled`: another load of the record took over, and its session comes through
            -- `loaded`. Any other reason leaves the player with no data.
            players.kick(userId, messages.loadFailed)
        end
    end

    local stopLoaded = playerData.signals.loaded.connect(function(id: PlayerDataTypes.Id)
        if type(id) ~= "number" then
            return
        end
        local userId: number = id
        local visit = visits[userId]
        if visit ~= nil and visit.phase ~= "gone" then
            visit.session = playerData.sessionOf(userId)
        elseif visit == nil and departed[userId] ~= nil and host.reloading(userId) then
            -- The library loaded the record again for a player who left meanwhile: nobody else
            -- will ever release it. A load of the game is not a reload, and is left alone.
            departed[userId] = nil
            local orphan = playerData.sessionOf(userId)
            if orphan ~= nil then
                services.report.count("players.reloadReleased", 1)
                services.tasks.spawn(function()
                    playerData.releaseAsync(orphan, "Left")
                end)
            end
        end
    end)
    local stopObserving = players.observe(function(userId: number, left: (onLeft: () -> ()) -> ())
        local visit: Visit = { phase = "loading", session = nil }
        visits[userId] = visit
        -- A reload still on its way belongs to this visit now: its load waits for that reload
        -- and takes its session (`load`), and `loaded` gives it the session meanwhile.
        departed[userId] = nil
        left(function()
            visit.phase = "gone"
            if visits[userId] == visit then
                visits[userId] = nil
            end
            local loaded = visit.session
            if loaded == nil then
                return
            end
            if visits[userId] == nil and playerData.sessionOf(userId) ~= loaded then
                -- That session ended before the player left. A load gives up within
                -- `LOAD_TIMEOUT_MAX_SECONDS` at any period, so the visit is forgotten after it.
                departed[userId] = visit
                services.tasks.delay(SessionFormat.LOAD_TIMEOUT_MAX_SECONDS, function()
                    if departed[userId] == visit then
                        departed[userId] = nil
                    end
                end)
            end
            playerData.releaseAsync(loaded, "Left")
        end)
        services.tasks.spawn(function()
            load(userId, visit)
        end)
    end)
    local listenFailed = players.teleportFailed
    local stopFailed = if listenFailed == nil
        then nil
        else listenFailed(function(userId: number, result: ServiceTypes.TeleportResult)
            local visit = visits[userId]
            if visit == nil or not teleportKeepsPlayer(result) then
                return
            end
            if visit.phase == "loading" then
                -- A load of this visit is on its way: one load at a time.
                return
            elseif visit.phase == "gone" then
                return
            elseif visit.phase == "present" then
                if playerData.sessionOf(userId) == nil then
                    services.report.count("players.teleportFailedReload", 1)
                    -- `load` waits for a reload of the library first, when one is on its way.
                    services.tasks.spawn(function()
                        load(userId, visit)
                    end)
                end
            else
                exhaustiveMatch(visit.phase)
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
