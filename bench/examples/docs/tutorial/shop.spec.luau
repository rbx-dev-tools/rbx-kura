local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local createFakeRoblox = require("../createFakeRoblox")
local shop = require("./shop")

local ALICE = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("the sword costs 100 coins, all or nothing, and is bought once", function(expect)
        local world = Testing.createMemoryWorld()
        local server = createFakeRoblox(world, "server-a")
        server.run(shop)
        server.join(ALICE)
        server.prompt(ALICE)
        expect.equal(server.told(ALICE), {}, "no sword without the coins")
        for _ = 1, 12 do
            server.minute()
        end
        expect.equal(server.stat(ALICE, "Coins"), 120)
        server.prompt(ALICE)
        expect.equal(server.told(ALICE), { "You bought a sword!" })
        expect.equal(server.stat(ALICE, "Coins"), 20)
        for _ = 1, 10 do
            server.minute()
        end
        server.prompt(ALICE)
        expect.equal(server.told(ALICE), { "You bought a sword!" }, "a second sword is refused")
        expect.equal(server.stat(ALICE, "Coins"), 120, "and its coins stay")
        expect.equal(world.failures, {})
    end)
end
