local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local adminGive = require("./adminGive")
local declareCoins = require("./coins")

local USER = 1234567890
local GIVEN = "Given: at the player's next load, or their server's next save."

return function(spec: SpecTypes.Spec)
    spec.test("coins are given once to a player offline, here, and on another server", function(expect)
        local world = Testing.createMemoryWorld()
        local function start(job: string)
            local playerData =
                PlayerData.createPlayerData({ services = world.server(job), game = "docs", dataVersion = 1 })
            local shared = declareCoins(playerData)
            return playerData, shared.coins, adminGive(playerData, shared.coins)
        end
        local a, coins, give = start("a")
        local _, _, elsewhere = start("b")
        expect.equal(give(USER, 10, "ticket-1"), GIVEN, "offline")
        expect.equal(a.sessionOf(USER), nil, "no session was taken")
        local loaded = a.loadAsync(USER)
        expect.truthy(loaded.ok)
        expect.equal(a.read(USER, coins), { balance = 10 }, "applied by the load")

        expect.equal(give(USER, 5, "ticket-2"), GIVEN, "here")
        expect.equal(elsewhere(USER, 1, "ticket-3"), GIVEN, "from another server")
        expect.equal(elsewhere(USER, 1, "ticket-3"), GIVEN, "a retry")
        world.advance(25)
        expect.equal(a.read(USER, coins), { balance = 16 }, "each ticket once, after a save")
        expect.equal(world.failures, {})
    end)
end
