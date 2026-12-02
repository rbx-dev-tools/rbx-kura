local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local perks = require("./perks")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a perk is granted once, taken back, and saved either way", function(expect)
        local world = Testing.createMemoryWorld()
        local store = Kura.createStore({ services = world.server("a"), game = "docs", dataVersion = 1 })
        local vip = perks(store)
        local loaded = store.loadAsync(USER)
        expect.truthy(loaded.ok)
        expect.equal(vip.has(USER, "vip"), false)
        expect.truthy(store.apply(USER, vip.grant, "vip").ok)
        local again = store.apply(USER, vip.grant, "vip")
        expect.equal(if again.ok then nil else again.detail, "AlreadyOwned")
        expect.equal(vip.has(USER, "vip"), true)
        if loaded.ok then
            store.releaseAsync(loaded.value)
        end

        local other = Kura.createStore({ services = world.server("b"), game = "docs", dataVersion = 1 })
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
