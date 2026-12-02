local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local declareCoins = require("./coins")
local offlineEarnings = require("./offlineEarnings")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("the time away is paid once per session, from the service's stamps, and capped", function(expect)
        local world = Testing.createMemoryWorld()
        local function start(job: string)
            local playerData =
                PlayerData.createPlayerData({ services = world.server(job), game = "docs", dataVersion = 1 })
            local shared = declareCoins(playerData)
            offlineEarnings(playerData, shared.earn)
            return playerData, shared.coins
        end
        local a, coins = start("a")
        local first = a.loadAsync(USER)
        expect.equal(a.read(USER, coins), { balance = 0 }, "a new player is paid nothing")
        world.advance(1000)
        if first.ok then
            expect.equal(a.releaseAsync(first.value), "Saved")
        end
        world.advance(500)
        local b, again = start("b")
        local second = b.loadAsync(USER)
        expect.equal(b.read(USER, again), { balance = 500 })
        world.advance(30)
        if second.ok then
            expect.equal(b.releaseAsync(second.value), "Saved")
        end
        world.advance(100 * 3600)
        local c, last = start("c")
        c.loadAsync(USER)
        expect.equal(c.read(USER, last), { balance = 500 + 8 * 3600 })
        expect.equal(world.failures, {})
    end)
end
