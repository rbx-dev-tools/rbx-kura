local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local cooldowns = require("./cooldowns")
local declareCoins = require("./coins")

local USER = 1234567890
local HOUR = 3600

return function(spec: SpecTypes.Spec)
    spec.test("a chest opens once an hour, the wait is peeked, cleared and kept across servers", function(expect)
        local world = Testing.createMemoryWorld()
        local playerData = PlayerData.createPlayerData({ services = world.server("a"), game = "docs", dataVersion = 1 })
        local shared = declareCoins(playerData)
        local open = shared.coins.operation({
            name = "Chests.open",
            run = function(data, amount: number)
                return { balance = data.balance + amount }, nil
            end,
        })
        local clock = 1000000
        local waits = cooldowns(playerData, function(): number
            return clock
        end)
        local loaded = playerData.loadAsync(USER)
        expect.truthy(loaded.ok)
        expect.equal(waits.peek(USER, "Chests.open"), 0)
        expect.truthy(waits.use(USER, open, 50).ok)
        local again = waits.use(USER, open, 50)
        expect.equal(if again.ok then nil else again.reason, "Limited")
        expect.equal(playerData.read(USER, shared.coins), { balance = 50 }, "all or nothing")
        clock += 600
        expect.equal(waits.peek(USER, "Chests.open"), HOUR - 600)
        expect.truthy(playerData.apply(USER, waits.clear, "Chests.open").ok)
        expect.equal(waits.peek(USER, "Chests.open"), 0)
        expect.truthy(waits.use(USER, open, 50).ok)
        if loaded.ok then
            playerData.releaseAsync(loaded.value)
        end

        -- Another server whose clock is an hour behind: the wait is never longer than an hour.
        local other = PlayerData.createPlayerData({ services = world.server("b"), game = "docs", dataVersion = 1 })
        local otherCoins = declareCoins(other)
        local otherOpen = otherCoins.coins.operation({
            name = "Chests.open",
            run = function(data, amount: number)
                return { balance = data.balance + amount }, nil
            end,
        })
        local behind = clock - HOUR
        local there = cooldowns(other, function(): number
            return behind
        end)
        expect.truthy(other.loadAsync(USER).ok)
        expect.equal(there.peek(USER, "Chests.open"), HOUR, "kept, and clamped to the full wait")
        local refused = there.use(USER, otherOpen, 50)
        expect.equal(if refused.ok then nil else refused.reason, "Limited")
        expect.equal(world.failures, {})
    end)
end
