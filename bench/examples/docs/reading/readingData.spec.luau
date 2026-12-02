local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local readingData = require("./readingData")

type Coins = { balance: number }

local ALICE, BOB = 1234567890, 1234567891

return function(spec: SpecTypes.Spec)
    spec.test("read, observe, changed, waitForLoadAsync and viewAsync answer what the page says", function(expect)
        local world = Testing.createMemoryWorld()
        local store = Kura.createStore({ services = world.server("server-a"), storeName = "docs" })
        local coins = store.slice<<Coins>>({ key = "coins", default = { balance = 0 } })
        local earn = coins.operation({
            name = "Coins.earn",
            run = function(data, amount: number)
                return { balance = data.balance + amount }, nil
            end,
        })
        local spend = coins.operation({
            name = "Coins.spend",
            run = function(data, amount: number)
                return { balance = data.balance - amount }, nil
            end,
        })
        local shown: { number } = {}
        local logged: { string } = {}
        local reads = readingData(store, coins, function(_userId: number, balance: number)
            table.insert(shown, balance)
        end, function(text: string)
            table.insert(logged, text)
        end)
        local alice = { UserId = ALICE }

        expect.equal(reads.balanceOf(alice), nil, "not held yet")
        expect.truthy(store.loadAsync(ALICE).ok)
        store.apply(ALICE, earn, 50)
        store.apply(ALICE, spend, 20)
        expect.equal(reads.balanceOf(alice), 30)
        expect.equal(shown, { 0, 50, 30 }, "observe: the loaded value, then each change")
        expect.equal(logged, { `{ALICE} spent 20 coins (Coins.spend)` })
        reads.stop()
        store.apply(ALICE, earn, 5)
        expect.equal(#shown, 3, "stopped")
        expect.equal(reads.balanceWhenLoaded(alice), 35)

        local session = store.sessionOf(ALICE)
        expect.truthy(session ~= nil and store.releaseAsync(session) == "Saved")
        local other = Kura.createStore({ services = world.server("server-b"), storeName = "docs" })
        local otherCoins = other.slice<<Coins>>({ key = "coins", default = { balance = 0 } })
        local fromB = readingData(other, otherCoins, function() end, function() end)
        expect.equal(fromB.balanceOfAnyone(ALICE), 35, "an offline player, read from the saved data")
        expect.equal(fromB.balanceOfAnyone(BOB), nil, "a player with no saved data")
        expect.equal(fromB.balanceOf(alice), nil, "a view takes no session")
        expect.equal(world.failures, {})
    end)
end
