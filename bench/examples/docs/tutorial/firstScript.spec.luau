local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local createFakeRoblox = require("../createFakeRoblox")
local firstScript = require("./firstScript")

local ALICE = 1234567890
local BOB = 1234567891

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
        -- No change happened on this server: the value comes from the call of `coins.observe`
        -- inside the binder, which sees the session already held.
        expect.equal(b.stat(ALICE, "Coins"), 20, "saved by the first server, loaded by the second")
        expect.equal(world.failures, {})
    end)

    spec.test("each player has one leaderstats of their own, removed when their session ends", function(expect)
        local world = Testing.createMemoryWorld()
        local a = createFakeRoblox(world, "server-a")
        a.run(firstScript)
        a.join(ALICE)
        a.minute()
        a.join(BOB)
        expect.equal(a.leaderstatsOf(ALICE), 1, "built once, not again at each change")
        expect.equal(a.leaderstatsOf(BOB), 1)
        expect.equal(a.stat(ALICE, "Coins"), 10)
        expect.equal(a.stat(BOB, "Coins"), 0, "the change of another player is not shown here")
        a.minute()
        expect.equal(a.leaderstatsOf(ALICE), 1)
        expect.equal(a.stat(ALICE, "Coins"), 20)
        expect.equal(a.stat(BOB, "Coins"), 10)

        a.leave(ALICE)
        world.advance(10)
        expect.equal(a.leaderstatsOf(ALICE), 1, "the folder stays under the Player, which Roblox removes")
        a.minute()
        expect.equal(a.stat(BOB, "Coins"), 20, "the other player is still kept up to date")
        expect.equal(world.failures, {})
    end)
end
