local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local declareCoins = require("./coins")
local exportOnRequest = require("./exportOnRequest")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a player's record is exported while the player plays on another server", function(expect)
        local world = Testing.createMemoryWorld()
        local function config(services: Kura.Services): Kura.Config
            return { services = services, storeName = "docs" }
        end
        local playing = Kura.createStore(config(world.server("a")))
        local game = declareCoins(playing)
        expect.truthy(playing.loadAsync(USER).ok, "loaded")
        playing.apply(USER, game.earn, 30)
        expect.equal(playing.saveAsync(USER), "Saved")

        local admin = Kura.createStore(config(world.server("b")))
        declareCoins(admin)
        local encoded: { unknown } = {}
        local answer = exportOnRequest.exportPlayer(admin, USER, function(value: unknown): string
            table.insert(encoded, value)
            return "json"
        end)
        expect.equal(answer, "json")
        local exported = encoded[1] :: Kura.PlayerExport -- the value the recipe encoded
        expect.equal(#exported.records, 1, "the profile")
        expect.equal(exported.records[1].data, { coins = { balance = 30 } })
        expect.equal(admin.sessionOf(USER), nil, "nothing taken")
        expect.equal(world.failures, {})
    end)
end
