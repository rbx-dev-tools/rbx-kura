local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local createFakeRoblox = require("../createFakeRoblox")
local firstScript = require("./firstScript")

local ALICE = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("coins come every minute, show on the leaderboard and are there on the next visit", function(expect)
        local world = Testing.createMemoryWorld()
        local a = createFakeRoblox(world, "server-a")
        a.run(firstScript)
        a.join(ALICE)
        expect.equal(a.stat(ALICE, "Coins"), 0, "a new player starts at the default")
        a.minute()
        a.minute()
        expect.equal(a.stat(ALICE, "Coins"), 20)
        a.leave(ALICE)
        world.advance(10)

        local b = createFakeRoblox(world, "server-b")
        b.run(firstScript)
        b.join(ALICE)
        expect.equal(b.stat(ALICE, "Coins"), 20, "saved by the first server, loaded by the second")
        expect.equal(world.failures, {})
    end)
end
