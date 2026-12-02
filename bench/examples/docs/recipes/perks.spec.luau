local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local perks = require("./perks")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a perk is granted once, taken back, and saved either way", function(expect)
        local world = Testing.createMemoryWorld()
        local playerData = PlayerData.createPlayerData({ services = world.server("a"), game = "docs", dataVersion = 1 })
        local vip = perks(playerData)
        local loaded = playerData.loadAsync(USER)
        expect.truthy(loaded.ok)
        expect.equal(vip.has(USER, "vip"), false)
        expect.truthy(playerData.apply(USER, vip.grant, "vip").ok)
        local again = playerData.apply(USER, vip.grant, "vip")
        expect.equal(if again.ok then nil else again.detail, "AlreadyOwned")
        expect.equal(vip.has(USER, "vip"), true)
        if loaded.ok then
            playerData.releaseAsync(loaded.value)
        end

        local other = PlayerData.createPlayerData({ services = world.server("b"), game = "docs", dataVersion = 1 })
        local there = perks(other)
        expect.truthy(other.loadAsync(USER).ok)
        expect.equal(there.has(USER, "vip"), true, "the grant was saved")
        expect.truthy(other.apply(USER, there.revoke, "vip").ok)
        expect.equal(there.has(USER, "vip"), false)
        local gone = other.apply(USER, there.revoke, "vip")
        expect.equal(if gone.ok then nil else gone.detail, "NotOwned")
        expect.equal(world.failures, {})
    end)
end
