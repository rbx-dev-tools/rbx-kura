local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local createGuild = require("./guild")

local ALICE, BOB = 1234567890, 1234567891

return function(spec: SpecTypes.Spec)
    spec.test("two servers deposit, withdraw, join and count on shared keys", function(expect)
        local world = Testing.createMemoryWorld()
        local function start(job: string)
            local playerData =
                PlayerData.createPlayerData({ services = world.server(job), game = "docs", dataVersion = 1 })
            local coins = playerData.slice<<{ balance: number }>>({ key = "coins", default = { balance = 0 } })
            return playerData, coins, createGuild(playerData, coins)
        end
        local a, coinsA, guildA = start("job-a")
        local b, coinsB, guildB = start("job-b")
        expect.truthy(a.loadAsync(ALICE).ok)
        expect.truthy(b.loadAsync(BOB).ok)
        coinsA.update(ALICE, function(data)
            return { balance = data.balance + 100 }
        end)

        local deposited = guildA.deposit(ALICE, "g1", 60)
        expect.equal(a.read(ALICE, coinsA), { balance = 40 }, "taken with the intent")
        world.advance(7)
        expect.equal(deposited.status(), "done")
        local withdrawn = guildB.withdraw(BOB, "g1", 25)
        local tooMuch = guildB.withdraw(BOB, "g1", 500)
        guildB.join("g1", BOB)
        guildA.hatched()
        guildB.hatched()
        world.advance(7)
        expect.equal(withdrawn.status(), "done")
        expect.equal(tooMuch.result(), { ok = false, reason = "Refused", detail = "Poor" })
        expect.equal(b.read(BOB, coinsB), { balance = 25 })
        world.advance(31)
        expect.equal(guildA.bank("g1"), 35)
        expect.equal(guildA.eggs(), 2)
        expect.equal(world.failures, {})
    end)
end
