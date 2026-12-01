local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local adminGive = require("./adminGive")
local declareCoins = require("./coins")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("coins are given to a player here, offline, and not to one on another server", function(expect)
        local world = Testing.createMemoryWorld()
        local function start(job: string)
            local playerData = PlayerData.createPlayerData(world.server(job), { game = "docs", dataVersion = 1 })
            local shared = declareCoins(playerData)
            return playerData, shared.coins, adminGive(playerData, shared.coins)
        end
        local a, coins, give = start("a")
        expect.equal(give(USER, 10), "Given.", "offline")
        expect.equal(a.sessionOf(USER), nil, "and released")
        local loaded = a.loadAsync(USER)
        expect.equal(give(USER, 5), "Given.", "here")
        expect.equal(a.read(USER, coins), { balance = 15 })
        local _, _, elsewhere = start("b")
        local answer: string? = nil
        coroutine.wrap(function()
            answer = elsewhere(USER, 1)
        end)()
        world.advance(30)
        expect.equal(answer, "Not given: Held.")
        expect.truthy(loaded.ok)
        expect.equal(a.read(USER, coins), { balance = 15 })
        expect.equal(world.failures, {})
    end)
end
