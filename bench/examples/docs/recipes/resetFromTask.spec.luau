local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local declareCoins = require("./coins")
local resetFromTask = require("./resetFromTask")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a task resets a player once no server of the game holds the record", function(expect)
        local world = Testing.createMemoryWorld()
        expect.equal(resetFromTask(USER, world.server("task-1")), "No record.")

        local store = Kura.createStore({ services = world.server("game"), storeName = "docs" })
        local game = declareCoins(store)
        local loaded = store.loadAsync(USER)
        assert(loaded.ok, "loaded")
        store.apply(USER, game.earn, 30)
        expect.equal(store.saveAsync(USER), "Saved")
        expect.equal(
            resetFromTask(USER, world.server("task-2")),
            "Not reset: the player is playing, kick them and run again."
        )
        expect.equal(store.read(USER, game.coins), { balance = 30 })

        expect.equal(store.releaseAsync(loaded.value), "Saved")
        expect.equal(resetFromTask(USER, world.server("task-3")), "Reset (save: Saved).")
        expect.truthy(store.loadAsync(USER).ok, "loaded after the task")
        expect.equal(store.read(USER, game.coins), { balance = 0 })
        expect.equal(world.failures, {})
    end)
end
