local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local createFakeRoblox = require("../createFakeRoblox")
local refusals = require("./refusals")

local ALICE = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("the shop tells the player why a purchase did not go through", function(expect)
        local world = Testing.createMemoryWorld()
        local server = createFakeRoblox(world, "server-a")
        server.run(refusals)
        server.join(ALICE)
        server.prompt(ALICE)
        for _ = 1, 20 do
            server.minute()
        end
        server.prompt(ALICE)
        server.prompt(ALICE)
        expect.equal(server.told(ALICE), {
            "You need 100 coins.",
            "You bought a sword!",
            "You have a sword already.",
        })
        expect.equal(world.failures, {})
    end)
end
