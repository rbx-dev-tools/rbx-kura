local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local declareCoins = require("./coins")
local exportOnRequest = require("./exportOnRequest")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a player's records are exported while the player plays on another server", function(expect)
        local world = Testing.createMemoryWorld()
        local function config(services: PlayerData.Services): PlayerData.Config
            return { services = services, game = "docs", dataVersion = 1, kinds = { slot = { maxSlots = 2 } } }
        end
        local playing = PlayerData.createPlayerData(config(world.server("a")))
        local game = declareCoins(playing)
        playing.slice({ key = "world", default = { blocks = 0 }, kind = "slot" })
        expect.truthy(playing.loadAsync(USER).ok, "loaded")
        playing.apply(USER, game.earn, 30)
        local slot = playing.idOf({ kind = "slot", userId = USER, slot = "main" })
        expect.truthy(playing.createRecordAsync(slot).ok, "a slot")
        expect.equal(playing.saveAsync(USER), "Saved")

        local admin = PlayerData.createPlayerData(config(world.server("b")))
        declareCoins(admin)
        admin.slice({ key = "world", default = { blocks = 0 }, kind = "slot" })
        local encoded: { unknown } = {}
        local answer = exportOnRequest.exportPlayer(admin, USER, function(value: unknown): string
            table.insert(encoded, value)
            return "json"
        end)
        expect.equal(answer, "json")
        local exported = encoded[1] :: PlayerData.PlayerExport -- the value the recipe encoded
        expect.equal(#exported.records, 2, "the profile and its slot")
        expect.equal(exported.records[1].data, { coins = { balance = 30 } })
        expect.equal(exported.records[2].id, slot)
        expect.equal(admin.sessionOf(USER), nil, "nothing taken")
        expect.equal(world.failures, {})
    end)
end
