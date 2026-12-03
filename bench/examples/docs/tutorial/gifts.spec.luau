local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local createFakeRoblox = require("../createFakeRoblox")
local gifts = require("./gifts")

local ALICE, BOB, CAROL = 1234567890, 1234567891, 1234567892

return function(spec: SpecTypes.Spec)
    spec.test("coins reach a player online at once, and an offline player at their next visit", function(expect)
        local world = Testing.createMemoryWorld()
        local a = createFakeRoblox(world, "server-a")
        a.run(gifts)
        a.join(ALICE)
        a.join(BOB)
        for _ = 1, 10 do
            a.minute()
        end
        expect.equal(a.stat(ALICE, "Coins"), 100)

        a.fire(ALICE, "GiftCoins", BOB, 30)
        a.fire(ALICE, "GiftCoins", CAROL, 50)
        a.fire(ALICE, "GiftCoins", BOB, 500)
        a.fire(ALICE, "GiftCoins", "not a number", 5)
        local wrong: { unknown } = { 0, -5, 1.5, 0 / 0, math.huge, "5" }
        for _, bad in wrong do
            a.fire(ALICE, "GiftCoins", bad, 5)
            a.fire(ALICE, "GiftCoins", BOB, bad)
        end
        a.fire(ALICE, "GiftCoins", 999999999999, 5)
        expect.equal(a.stat(ALICE, "Coins"), 20, "both gifts leave at once; the others are refused")
        world.advance(60)
        expect.equal(a.stat(BOB, "Coins"), 130)

        local b = createFakeRoblox(world, "server-b")
        b.run(gifts)
        b.join(CAROL)
        world.advance(60)
        expect.equal(b.stat(CAROL, "Coins"), 50, "Carol was offline when the gift left")
        expect.equal(world.failures, {})
    end)
end
