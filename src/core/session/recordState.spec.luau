-- Where the record of an id stands on this server (requirement A29, design 32.1): "None" before a
-- load and after the end, "Loading" with what the load waits for, "Held", "Teleporting" and
-- "Releasing".
local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")

local USER_ID = 1234567890
local KEY = "u1234567890"

local function describe(state: PlayerDataTypes.RecordState, phase: PlayerDataTypes.LoadPhase?): string
    return if phase ~= nil then `{state} {phase}` else state
end

return function(spec: SpecTypes.Spec)
    spec.test("a record is None, then Loading while another server holds it, Held, and None again", function(expect)
        local world = createMemoryWorld()
        local holder = createCoinsGame(world, "job-b")
        expect.truthy(holder.playerData.loadAsync(USER_ID).ok, "held elsewhere")
        local game = createCoinsGame(world, "job-a")
        local playerData = game.playerData
        expect.equal(describe(playerData.state(USER_ID)), "None", "never loaded here")
        local services = world.server("job-a")
        local loaded: PlayerDataTypes.Result<PlayerDataTypes.Session>? = nil
        services.tasks.spawn(function()
            loaded = playerData.loadAsync(USER_ID)
        end)
        expect.equal(describe(playerData.state(USER_ID)), "Loading Waiting", "asked the holder for it")
        world.advance(30)
        local result = loaded
        assert(result ~= nil and result.ok, "loaded once the holder released it")
        expect.equal(describe(playerData.state(USER_ID)), "Held")
        expect.equal(describe(holder.playerData.state(USER_ID)), "None", "the holder released it")

        world.setOutage(true)
        local released: PlayerDataTypes.SaveOutcome? = nil
        services.tasks.spawn(function()
            released = playerData.releaseAsync(result.value)
        end)
        expect.equal(describe(playerData.state(USER_ID)), "Releasing", "its write is tried again")
        world.setOutage(false)
        world.advance(30)
        expect.equal(released, "Saved")
        expect.equal(describe(playerData.state(USER_ID)), "None", "released")
    end)

    spec.test("a load that cannot read the key is Reading, and a record taken is Resolving", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local playerData = game.playerData
        local services = world.server("job-a")
        playerData.host.register({
            name = "slowLoad",
            zones = {},
            resolveOnLoad = function(): boolean
                services.tasks.wait(2)
                return true
            end,
        })
        world.setOutage(true)
        services.tasks.spawn(function()
            playerData.loadAsync(USER_ID)
        end)
        expect.equal(describe(playerData.state(USER_ID)), "Loading Reading")
        world.setOutage(false)
        world.advance(1.5)
        expect.equal(describe(playerData.state(USER_ID)), "Loading Resolving", "taken, not yet loaded")
        expect.equal(playerData.sessionOf(USER_ID), nil, "the game cannot read it yet")
        world.advance(5)
        expect.equal(describe(playerData.state(USER_ID)), "Held")
    end)

    spec.test("a teleport whose write is unknown is Teleporting until it is settled", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local playerData = game.playerData
        expect.truthy(playerData.loadAsync(USER_ID).ok, "loaded")
        world.failNext("UpdateAsync", KEY, "after")
        local result = playerData.teleportAsync(USER_ID, function() end)
        expect.equal(if result.ok then "ok" else result.reason, "SaveUnknown")
        expect.equal(describe(playerData.state(USER_ID)), "Teleporting")
        world.advance(30)
        expect.equal(
            describe(playerData.state(USER_ID)),
            "Held",
            "settled: the player was not sent and keeps a session"
        )
    end)
end
