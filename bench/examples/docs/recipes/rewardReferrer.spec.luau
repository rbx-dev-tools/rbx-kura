local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local declareCoins = require("./coins")
local rewardReferrer = require("./rewardReferrer")

local REFERRER = 1234567890
local CREDITED = "Credited: at the referrer's next load, or their server's next save."

return function(spec: SpecTypes.Spec)
    spec.test("a referral credits the referrer once, offline, here, or on another server", function(expect)
        local world = Testing.createMemoryWorld()
        local function start(job: string)
            local store = Kura.createStore({ services = world.server(job), storeName = "docs" })
            local shared = declareCoins(store)
            return store, shared.coins, rewardReferrer(store, shared.coins)
        end
        local a, coins, refer = start("a")
        local _, _, elsewhere = start("b")

        -- Offline: the order waits in the record, and the next load applies it.
        expect.equal(refer(REFERRER, 1000000001), CREDITED, "offline")
        expect.equal(a.sessionOf(REFERRER), nil, "no session was taken")
        local loaded = a.loadAsync(REFERRER)
        expect.truthy(loaded.ok)
        expect.equal(a.read(REFERRER, coins), { balance = 50 }, "applied by the load")

        -- Online, here and on another server; a retry and a second join of the same player.
        expect.equal(refer(REFERRER, 1000000002), CREDITED, "here")
        expect.equal(elsewhere(REFERRER, 1000000003), CREDITED, "from another server")
        expect.equal(elsewhere(REFERRER, 1000000003), CREDITED, "a retry, or a second join")
        world.advance(25)
        expect.equal(a.read(REFERRER, coins), { balance = 150 }, "each new player once, after a save")
        expect.equal(world.failures, {})
    end)

    spec.test("a popular referrer is never blocked by the per-sender limit", function(expect)
        local world = Testing.createMemoryWorld()
        local store = Kura.createStore({ services = world.server("a"), storeName = "docs" })
        local shared = declareCoins(store)
        local refer = rewardReferrer(store, shared.coins)
        -- 15 joins while the referrer is offline: more than the 10 one sender may leave.
        for index = 1, 15 do
            expect.equal(refer(REFERRER, 1000000000 + index), CREDITED, `join {index}`)
        end
        local loaded = store.loadAsync(REFERRER)
        expect.truthy(loaded.ok)
        expect.equal(store.read(REFERRER, shared.coins), { balance = 750 }, "all 15 credited")
        expect.equal(world.failures, {})
    end)
end
