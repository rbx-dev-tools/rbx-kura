-- The health of the data stores (requirement A32, design 32.3): counted over a window, back to
-- healthy on its own, and fed by the calls of the core.
local HealthFormat = require("./HealthFormat")
local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createCoinsGame = require("../../testing/createCoinsGame")
local createHealth = require("./createHealth")
local createMemoryWorld = require("../../testing/createMemoryWorld")

local USER_ID = 1234567890
local KEY = "u1234567890"

return function(spec: SpecTypes.Spec)
    spec.test("incidents degrade, then put out, and leave the window on their own", function(expect)
        local world = createMemoryWorld()
        local services = world.server("job-a")
        local moves: { PlayerDataTypes.Health } = {}
        local health = createHealth(services.clocks.clock, services.tasks.delay, function(): boolean
            return false
        end, function(state: PlayerDataTypes.Health)
            table.insert(moves, state)
        end)
        health.called("answered")
        health.called("failed")
        expect.equal(health.state(), "Healthy", "one incident is noise")
        health.called("throttled")
        expect.equal(health.state(), "Degraded")
        health.called("timeout")
        health.called("failed")
        health.called("failed")
        expect.equal(health.state(), "Outage", "five incidents in six calls")
        expect.equal(moves, { "Degraded", "Outage" })

        world.advance(HealthFormat.WINDOW_SECONDS + 2)
        expect.equal(moves, { "Degraded", "Outage", "Healthy" }, "the timer judges again with no call")
        expect.equal(health.state(), "Healthy")
    end)

    spec.test("a budget that holds the saves back degrades", function(expect)
        local world = createMemoryWorld()
        local services = world.server("job-a")
        local held = false
        local health = createHealth(services.clocks.clock, services.tasks.delay, function(): boolean
            return held
        end, function(_: PlayerDataTypes.Health) end)
        expect.equal(health.state(), "Healthy")
        held = true
        expect.equal(health.state(), "Degraded")
    end)

    spec.test("the saves of an instance that fail move its health, and the signal tells it", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        local playerData = game.playerData
        local moves: { PlayerDataTypes.Health } = {}
        playerData.signals.healthChanged.connect(function(state: PlayerDataTypes.Health)
            table.insert(moves, state)
        end)
        expect.truthy(playerData.loadAsync(USER_ID).ok)
        expect.equal(playerData.health(), "Healthy")
        world.failNext("UpdateAsync", KEY, "before")
        playerData.saveAsync(USER_ID)
        world.failNext("UpdateAsync", KEY, "before")
        playerData.saveAsync(USER_ID)
        expect.equal(playerData.health(), "Degraded")
        expect.equal(moves, { "Degraded" })
        world.advance(HealthFormat.WINDOW_SECONDS + 2)
        expect.equal(playerData.health(), "Healthy")
        expect.equal(moves, { "Degraded", "Healthy" })
    end)
end
