local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local changeSafely = require("./changeSafely")
local declareCoins = require("./coins")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a record is read freely and changed only while no server holds it", function(expect)
        local world = Testing.createMemoryWorld()
        local store = Kura.createStore({ services = world.server("game"), storeName = "docs" })
        local game = declareCoins(store)
        -- A view is kept 30 seconds per server, so each run of the tool is a new server.
        local function runTool(job: string): string
            local tool = Kura.createStore({ services = world.server(job), storeName = "docs" })
            declareCoins(tool)
            return changeSafely(tool, USER)
        end
        expect.equal(runTool("tool-1"), "Nothing to change.", "no record yet")

        local loaded = store.loadAsync(USER)
        assert(loaded.ok, "loaded")
        store.apply(USER, game.earn, 30)
        expect.equal(store.saveAsync(USER), "Saved")
        expect.equal(runTool("tool-2"), "Not reset: the player is playing.", "a live server holds it")
        expect.equal(store.read(USER, game.coins), { balance = 30 }, "the holder's data is untouched")

        expect.equal(store.releaseAsync(loaded.value), "Saved")
        expect.equal(runTool("tool-3"), "Reset.")
        expect.truthy(store.loadAsync(USER).ok, "loaded after the reset")
        expect.equal(store.read(USER, game.coins), { balance = 0 })
        expect.equal(world.failures, {})
    end)
end
