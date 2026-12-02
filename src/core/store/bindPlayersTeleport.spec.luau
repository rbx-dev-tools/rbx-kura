-- `bindPlayers` around teleports (requirement E9): what TeleportInitFailed reloads, one load at a
-- time per player beside the library's own reload, and the loads it must leave alone.
local SpecTypes = require("../../../bench/spec/SpecTypes")
local StoreTypes = require("./StoreTypes")
local TestingTypes = require("../../testing/TestingTypes")
local bindPlayers = require("./bindPlayers")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createPlayersPort = require("../../testing/createPlayersPort")
local interceptCalls = require("../../testing/interceptCalls")

local USER_ID = 1234567890
local MESSAGES: StoreTypes.PlayerMessages = { loadFailed = "no data", sessionLost = "moved" }

type Stage = {
    world: TestingTypes.MemoryWorld,
    game: createCoinsGame.CoinsGame,
    players: TestingTypes.PlayersStage,
    loads: { count: number },
}

local function stage(world: TestingTypes.MemoryWorld): Stage
    local game = createCoinsGame(world, "job-a")
    local services = game.playerData.host.services -- the instance's: what bindPlayers reads
    local players = createPlayersPort(services.tasks.spawn)
    services.players = players.port
    bindPlayers(game.playerData, MESSAGES)
    local loads = { count = 0 }
    game.playerData.signals.loaded.connect(function()
        loads.count += 1
    end)
    return { world = world, game = game, players = players, loads = loads }
end

return function(spec: SpecTypes.Spec)
    spec.test("a session the game loads after a player teleported away is left alone", function(expect)
        local s = stage(createMemoryWorld())
        s.players.join(USER_ID)
        expect.truthy(s.game.playerData.teleportAsync(USER_ID, function() end).ok, "sent")
        s.players.leave(USER_ID)
        -- An admin tool of this server opens the record of the player who left, 20 s later.
        s.world.advance(20)
        local loaded = s.game.playerData.loadAsync(USER_ID)
        expect.truthy(loaded.ok)
        s.world.advance(5)
        expect.truthy(s.game.playerData.sessionOf(USER_ID) ~= nil, "nobody released the game's session")
        expect.equal(s.world.counts["players.reloadReleased"], nil)
    end)

    spec.test("TeleportInitFailed with IsTeleporting keeps the record released for the teleport", function(expect)
        local s = stage(createMemoryWorld())
        s.players.join(USER_ID)
        expect.truthy(s.game.playerData.teleportAsync(USER_ID, function() end).ok, "sent")
        -- A second teleport of the same player fails: the first one is still under way.
        s.players.failTeleport(USER_ID, "IsTeleporting")
        s.world.advance(5)
        expect.equal(s.loads.count, 1, "nothing loaded for a player in transit")
        expect.equal(s.game.playerData.sessionOf(USER_ID), nil)
        -- A failure that keeps the player here loads the record again.
        s.players.failTeleport(USER_ID, "Flooded")
        expect.equal(s.loads.count, 2)
        expect.truthy(s.game.playerData.sessionOf(USER_ID) ~= nil)
        expect.equal(s.players.kicks, {})
    end)

    spec.test("TeleportInitFailed while the library reloads waits for that reload: one load", function(expect)
        local s = stage(createMemoryWorld())
        s.players.join(USER_ID)
        s.game.playerData.apply(USER_ID, s.game.earn, 5)
        -- The event comes while the teleport call is still away, and the call then raises.
        local result = s.game.playerData.teleportAsync(USER_ID, function()
            s.players.failTeleport(USER_ID)
            error("the place is closed", 0)
        end)
        expect.equal(if result.ok then "ok" else result.reason, "SendFailed", "loaded again by the library")
        s.world.advance(5)
        expect.equal(s.loads.count, 2, "the arrival and the library's reload, no third load")
        expect.equal(s.game.balance(USER_ID), 5)
        expect.equal(s.players.kicks, {})
        -- The visit holds the reloaded session: the departure releases it.
        s.players.leave(USER_ID)
        expect.equal(s.game.playerData.sessionOf(USER_ID), nil)
        expect.equal(#s.world.failures, 0)
    end)

    spec.test("a load of the visit given up for another load kicks nobody", function(expect)
        local game: createCoinsGame.CoinsGame? = nil
        local first = true
        local world = interceptCalls(createMemoryWorld(), function(when: TestingTypes.FailWhen, op: string)
            local running = game
            if first and running ~= nil and when == "before" and op == "UpdateAsync" then
                -- The game loads the record itself while the load of the arrival is away.
                first = false
                coroutine.wrap(function()
                    running.playerData.loadAsync(USER_ID)
                end)()
            end
        end)
        local s = stage(world)
        game = s.game
        s.players.join(USER_ID)
        world.advance(30)
        expect.equal(s.players.kicks, {}, "the player keeps the session the other load got")
        expect.truthy(s.game.playerData.sessionOf(USER_ID) ~= nil)
    end)
end
