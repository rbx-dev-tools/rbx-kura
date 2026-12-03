-- A players port a spec drives: `join` and `leave` stand for PlayerAdded and PlayerRemoving of one
-- Player object, `failTeleport` for TeleportInitFailed. What a departure calls runs in a thread
-- of its own (`spawn`), as the port over the engine does, so a release that waits does not hold
-- whoever made the player leave.
--
-- Every observer sees every visit, as every connection to PlayerAdded does on Roblox: a game with
-- two stores (its players and its pets) calls `bindPlayers` on each, and both load the player.
local ServiceTypes = require("../core/services/ServiceTypes")
local TestingTypes = require("./TestingTypes")

type Joined = (userId: number, left: (onLeft: () -> ()) -> ()) -> ()
type Failed = (userId: number, result: ServiceTypes.TeleportResult) -> ()

local function createPlayersPort(spawn: (fn: () -> ()) -> ()): TestingTypes.PlayersStage
    -- Each in a table of its own, so the function that stops one observer finds it.
    local observers: { { joined: Joined } } = {}
    local failures: { { failed: Failed } } = {}
    -- What each visit calls when it ends, by user id, every observer's.
    local leaving: { [number]: { () -> () } } = {}
    local kicks: { string } = {}
    local port: ServiceTypes.PlayersPort = {
        observe = function(callback: Joined): () -> ()
            local observer = { joined = callback }
            table.insert(observers, observer)
            return function()
                local index = table.find(observers, observer)
                if index ~= nil then
                    table.remove(observers, index)
                end
            end
        end,
        kick = function(userId: number, message: string)
            table.insert(kicks, `{userId} {message}`)
        end,
        teleportFailed = function(callback: Failed): () -> ()
            local listener = { failed = callback }
            table.insert(failures, listener)
            return function()
                local index = table.find(failures, listener)
                if index ~= nil then
                    table.remove(failures, index)
                end
            end
        end,
    }
    return {
        port = port,
        kicks = kicks,
        present = function(userId: number): boolean
            local visit = leaving[userId]
            return visit ~= nil and #visit > 0
        end,
        join = function(userId: number)
            local visit: { () -> () } = {}
            leaving[userId] = visit
            for _, observer in table.clone(observers) do
                observer.joined(userId, function(onLeft: () -> ())
                    table.insert(visit, onLeft)
                end)
            end
        end,
        leave = function(userId: number)
            local visit = leaving[userId]
            leaving[userId] = nil
            if visit == nil then
                return
            end
            for _, onLeft in visit do
                spawn(onLeft)
            end
        end,
        failTeleport = function(userId: number, result: ServiceTypes.TeleportResult?)
            for _, listener in table.clone(failures) do
                listener.failed(userId, result or "Failure")
            end
        end,
    }
end

return createPlayersPort
