-- The default link between players and sessions: load on arrival, release on departure, and a
-- player sent away when the load fails (requirements E5, P4).
local ServiceTypes = require("../services/ServiceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local bindPlayers = require("./bindPlayers")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")

local USER_ID = 1234567890
local MESSAGES: bindPlayers.Messages = { loadFailed = "no data", sessionLost = "moved" }

-- A players port the spec drives: `join` and `leave` stand for PlayerAdded and PlayerRemoving.
local function createPlayers()
    local joined: ((userId: number, left: (onLeft: () -> ()) -> ()) -> ())? = nil
    local leaving: { [number]: () -> () } = {}
    local kicks: { string } = {}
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
    }
    return {
        port = port,
        kicks = kicks,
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
                onLeft()
            end
        end,
    }
end

return function(spec: SpecTypes.Spec)
    spec.test("a player who arrives is loaded, and released when they leave", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local players = createPlayers()
        local services = world.server("job-a")
        services.players = players.port
        bindPlayers(game.playerData, services, MESSAGES)

        players.join(USER_ID)
        expect.equal(game.balance(USER_ID), 0, "loaded")
        game.playerData.apply(USER_ID, game.earn, 5)
        players.leave(USER_ID)
        expect.equal(game.balance(USER_ID), nil, "released")
        players.join(USER_ID)
        expect.equal(game.balance(USER_ID), 5, "and found again at the next visit")
        expect.equal(players.kicks, {})
    end)

    spec.test("a visit follows the session loaded again after a teleport that did not happen", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local players = createPlayers()
        local services = world.server("job-a")
        services.players = players.port
        bindPlayers(game.playerData, services, MESSAGES)

        players.join(USER_ID)
        game.playerData.apply(USER_ID, game.earn, 5)
        local result = game.playerData.teleportAsync(USER_ID, function()
            error("the place is closed", 0)
        end)
        expect.equal(if result.ok then "ok" else result.reason, "SendFailed")
        expect.equal(game.balance(USER_ID), 5, "loaded again here")
        game.playerData.apply(USER_ID, game.earn, 2)

        players.leave(USER_ID)
        expect.equal(game.balance(USER_ID), nil, "the departure releases the session the visit holds now")
        local other = createCoinsGame(world, "job-b")
        expect.truthy(other.playerData.loadAsync(USER_ID).ok, "the record is free for the next server")
        expect.equal(other.balance(USER_ID), 7)
        expect.equal(players.kicks, {})
    end)

    spec.test("a player whose load fails is sent away, and nothing is written", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local players = createPlayers()
        local services = world.server("job-a")
        services.players = players.port
        bindPlayers(game.playerData, services, MESSAGES)

        world.put("spec.player.test.v1", "u1234567890", { format = 99 })
        players.join(USER_ID)
        expect.equal(players.kicks, { "1234567890 no data" })
        expect.equal(world.stored("spec.player.test.v1", "u1234567890"), { format = 99 })
    end)
end
