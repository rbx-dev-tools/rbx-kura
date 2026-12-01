-- A players port a spec drives: `join` and `leave` stand for PlayerAdded and PlayerRemoving of one
-- Player object, `failTeleport` for TeleportInitFailed. What a departure calls runs in a thread
-- of its own (`spawn`), as the port over the engine does, so a release that waits does not hold
-- whoever made the player leave.
local ServiceTypes = require("../core/services/ServiceTypes")
local TestingTypes = require("./TestingTypes")

local function createPlayersPort(spawn: (fn: () -> ()) -> ()): TestingTypes.PlayersStage
    local joined: ((userId: number, left: (onLeft: () -> ()) -> ()) -> ())? = nil
    local leaving: { [number]: () -> () } = {}
    local kicks: { string } = {}
    local failed: ((userId: number, result: ServiceTypes.TeleportResult) -> ())? = nil
    local port: ServiceTypes.PlayersPort = {
        observe = function(callback)
            joined = callback
            return function()
                joined = nil
            end
        end,
        kick = function(userId: number, message: string)
            table.insert(kicks, `{userId} {message}`)
        end,
        teleportFailed = function(callback: (userId: number, result: ServiceTypes.TeleportResult) -> ()): () -> ()
            failed = callback
            return function()
                failed = nil
            end
        end,
    }
    return {
        port = port,
        kicks = kicks,
        present = function(userId: number): boolean
            return leaving[userId] ~= nil
        end,
        join = function(userId: number)
            local callback = joined
            if callback ~= nil then
                callback(userId, function(onLeft: () -> ())
                    leaving[userId] = onLeft
                end)
            end
        end,
        leave = function(userId: number)
            local onLeft = leaving[userId]
            leaving[userId] = nil
            if onLeft ~= nil then
                spawn(onLeft)
            end
        end,
        failTeleport = function(userId: number, result: ServiceTypes.TeleportResult?)
            local callback = failed
            if callback ~= nil then
                callback(userId, result or "Failure")
            end
        end,
    }
end

return createPlayersPort
