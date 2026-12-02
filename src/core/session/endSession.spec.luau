-- Why a session ends (requirement A30, design 32.1): `released` gives how its release ended and
-- why it ended, and the last call of the `beforeSave` hooks gets the same reason.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local StoreTypes = require("../store/StoreTypes")
local TestingTypes = require("../../testing/TestingTypes")
local bindPlayers = require("../store/bindPlayers")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")

local USER_ID = 1234567890
local MESSAGES: StoreTypes.PlayerMessages = { loadFailed = "no data", sessionLost = "moved" }

type Game = createCoinsGame.CoinsGame

-- What `released` said and what the last call of the hooks got, as "<how> <reason>" each.
type Heard = { released: { string }, lasts: { string } }

local function listen(game: Game): Heard
    local heard: Heard = { released = {}, lasts = {} }
    game.playerData.signals.released.connect(function(_id, how, reason)
        table.insert(heard.released, `{how} {reason}`)
    end)
    game.playerData.beforeSave(function(_id, last, reason)
        if last then
            table.insert(heard.lasts, `last {reason or "nil"}`)
        elseif reason ~= nil then
            table.insert(heard.lasts, "a reason on a save that is not the last")
        end
    end)
    return heard
end

local function held(world: TestingTypes.MemoryWorld, jobId: string): (Game, Heard)
    local game = createCoinsGame(world, jobId)
    local heard = listen(game)
    assert(game.playerData.loadAsync(USER_ID).ok, "loaded")
    return game, heard
end

local function sessionOf(game: Game): PlayerDataTypes.Session
    local session = game.playerData.sessionOf(USER_ID)
    assert(session ~= nil, "held")
    return session
end

return function(spec: SpecTypes.Spec)
    spec.test("a release of the game is Released, or Left when it says so, and nothing else", function(expect)
        local world = createMemoryWorld()
        local game, heard = held(world, "job-a")
        expect.equal(game.playerData.saveAsync(USER_ID), "Saved")
        expect.equal(game.playerData.releaseAsync(sessionOf(game)), "Saved")
        expect.equal(heard.released, { "Saved Released" })
        expect.equal(heard.lasts, { "last Released" }, "the hooks of the last save get the same reason")

        expect.truthy(game.playerData.loadAsync(USER_ID).ok, "loaded again")
        expect.equal(game.playerData.releaseAsync(sessionOf(game), "Left"), "Saved")
        expect.equal(heard.released[2], "Saved Left")

        expect.truthy(game.playerData.loadAsync(USER_ID).ok, "loaded again")
        local session = sessionOf(game)
        local wrong = expect.fails(function()
            -- any: a reason the type refuses, given anyway to reach the check made at run time.
            local untyped: any = "Shutdown"
            game.playerData.releaseAsync(session, untyped)
        end, "a reason of the library's own")
        expect.truthy(string.find(wrong, 'must be "Left" or "Released"', 1, true) ~= nil, wrong)
        expect.equal(game.playerData.state(USER_ID), "Held", "nothing was released")
    end)

    spec.test("bindPlayers releases a player who leaves as Left", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local heard = listen(game)
        bindPlayers(game.playerData, world.server("job-a"), MESSAGES)
        local players = world.players("job-a")
        players.join(USER_ID)
        expect.equal(game.playerData.state(USER_ID), "Held")
        players.leave(USER_ID)
        world.advance(1)
        expect.equal(heard.released, { "Saved Left" })
        expect.equal(heard.lasts, { "last Left" })
    end)

    spec.test("the shutdown, a teleport, a newer load and another server each say so", function(expect)
        local world = createMemoryWorld()
        local closed, closedHeard = held(world, "job-a")
        world.close("job-a")
        world.advance(5)
        expect.equal(closed.playerData.state(USER_ID), "None")
        expect.equal(closedHeard.released, { "Saved Shutdown" })
        expect.equal(closedHeard.lasts, { "last Shutdown" })

        local sender, sent = held(world, "job-b")
        local result = sender.playerData.teleportAsync(USER_ID, function() end)
        expect.truthy(result.ok, "sent")
        expect.equal(sent.released, { "Saved Teleported" })
        expect.equal(sent.lasts, { "last Teleported" })

        local replaced, replacedHeard = held(world, "job-c")
        expect.truthy(replaced.playerData.loadAsync(USER_ID).ok, "a newer load on the same server")
        expect.equal(replacedHeard.released, { "Saved Replaced" })
        expect.equal(replacedHeard.lasts, { "last Replaced" })

        local services = world.server("job-d")
        local taker = createCoinsGame(world, "job-d")
        local taken: PlayerDataTypes.Result<PlayerDataTypes.Session>? = nil
        services.tasks.spawn(function()
            taken = taker.playerData.loadAsync(USER_ID)
        end)
        world.advance(30)
        local answer = taken
        expect.truthy(answer ~= nil and answer.ok, "taken by the other server")
        expect.equal(replacedHeard.released, { "Saved Replaced", "Requested Requested" })
        expect.equal(replacedHeard.lasts, { "last Replaced", "last Requested" })
    end)

    spec.test("an erasure releases the record here as Erased", function(expect)
        local world = createMemoryWorld()
        local game, heard = held(world, "job-a")
        local erased = game.playerData.eraseAsync(USER_ID)
        expect.truthy(erased.ok, "erased")
        expect.equal(heard.released, { "Saved Erased" })
        expect.equal(heard.lasts, { "last Erased" })
    end)
end
