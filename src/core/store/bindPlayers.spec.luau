-- The default link between players and sessions: load on arrival, release on departure, and a
-- player sent away when the load fails (requirements E5, P4).
local ServiceTypes = require("../services/ServiceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local StoreTypes = require("./StoreTypes")
local TestingTypes = require("../../testing/TestingTypes")
local asTable = require("../../libraries/asTable")
local bindPlayers = require("./bindPlayers")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local interceptCalls = require("../../testing/interceptCalls")

local USER_ID = 1234567890
local STORE, KEY = "spec.player.test.v1", "u1234567890"
local MESSAGES: StoreTypes.PlayerMessages = { loadFailed = "no data", sessionLost = "moved" }

-- The session id that owns the key, nil when the record is free.
local function ownerOf(world: TestingTypes.MemoryWorld): string?
    local record = asTable(world.stored(STORE, KEY))
    local meta = if record then asTable(record.meta) else nil
    local owner = if meta then asTable(meta.owner) else nil
    return if owner and type(owner.sessionId) == "string" then owner.sessionId else nil
end

-- A players port the spec drives: `join` and `leave` stand for PlayerAdded and PlayerRemoving.
local function createPlayers()
    local joined: ((userId: number, left: (onLeft: () -> ()) -> ()) -> ())? = nil
    local leaving: { [number]: () -> () } = {}
    local kicks: { string } = {}
    local failed: ((userId: number) -> ())? = nil
    local port: ServiceTypes.PlayersPort = {
        teleportFailed = function(callback: (userId: number) -> ()): () -> ()
            failed = callback
            return function()
                failed = nil
            end
        end,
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
        -- TeleportInitFailed for a player.
        failTeleport = function(userId: number)
            local callback = failed
            if callback ~= nil then
                callback(userId)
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

    spec.test(
        "a record loaded again for a player who left meanwhile is released, and nothing renews it",
        function(expect)
            local leaveAtNextCall = false
            local leave: (() -> ())? = nil
            local memory = createMemoryWorld()
            local world = interceptCalls(memory, function(when: TestingTypes.FailWhen, op: string)
                if leaveAtNextCall and when == "before" and op == "UpdateAsync" and leave ~= nil then
                    -- The player leaves while the load that follows the failed teleport is away.
                    leaveAtNextCall = false
                    leave()
                end
            end)
            local game = createCoinsGame(world, "job-a")
            local players = createPlayers()
            local services = world.server("job-a")
            services.players = players.port
            bindPlayers(game.playerData, services, MESSAGES)
            leave = function()
                players.leave(USER_ID)
            end

            players.join(USER_ID)
            game.playerData.apply(USER_ID, game.earn, 5)
            -- The game gives no `cancelled`: only the visit knows that the player is gone.
            local result = game.playerData.teleportAsync(USER_ID, function()
                leaveAtNextCall = true
                error("the place is closed", 0)
            end)
            expect.equal(leaveAtNextCall, false, "the player left during the load")
            expect.equal(if result.ok then "ok" else result.reason, "SendFailed", "the record was loaded again")
            expect.equal(game.playerData.sessionOf(USER_ID), nil, "and released at once: nobody is there to hold it")
            expect.equal(ownerOf(memory), nil, "the record is free")
            expect.equal(memory.counts["players.reloadReleased"], 1)

            local before = memory.stored(STORE, KEY)
            memory.advance(120)
            expect.equal(memory.stored(STORE, KEY), before, "no session of a player who left renews the record")
            local other = createCoinsGame(memory, "job-b")
            expect.truthy(other.playerData.loadAsync(USER_ID).ok, "the next server does not wait")
            expect.equal(other.balance(USER_ID), 5)
            expect.equal(#memory.failures, 0)
        end
    )

    spec.test("a session the game loads for an absent player is left alone", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local players = createPlayers()
        local services = world.server("job-a")
        services.players = players.port
        bindPlayers(game.playerData, services, MESSAGES)

        expect.truthy(game.playerData.loadAsync(USER_ID).ok)
        world.advance(30)
        expect.truthy(game.playerData.sessionOf(USER_ID) ~= nil, "nobody released it")
        expect.truthy(ownerOf(world) ~= nil)
    end)

    spec.test("TeleportInitFailed loads the record again for the visit of a player who was sent", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local players = createPlayers()
        local services = world.server("job-a")
        services.players = players.port
        bindPlayers(game.playerData, services, MESSAGES)
        local loads = 0
        game.playerData.signals.loaded.connect(function()
            loads += 1
        end)

        players.join(USER_ID)
        game.playerData.apply(USER_ID, game.earn, 5)
        -- An event for a player who holds a session changes nothing.
        players.failTeleport(USER_ID)
        expect.equal(loads, 1, "the session is kept")

        local result = game.playerData.teleportAsync(USER_ID, function() end)
        expect.truthy(result.ok, "sent")
        expect.equal(game.balance(USER_ID), nil, "released for the destination")
        players.failTeleport(USER_ID)
        expect.equal(loads, 2, "loaded again here: the player never left")
        expect.equal(game.balance(USER_ID), 5)
        expect.equal(world.counts["players.teleportFailedReload"], 1)
        expect.truthy(game.playerData.apply(USER_ID, game.earn, 2).ok)

        players.leave(USER_ID)
        expect.equal(ownerOf(world), nil, "the departure releases the session loaded again")
        players.failTeleport(USER_ID)
        expect.equal(loads, 2, "and nothing is loaded for a player who is gone")
        expect.equal(players.kicks, {})
        expect.equal(#world.failures, 0)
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
