local DocsFormat = require("../DocsFormat")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local createFakeRoblox = require("../createFakeRoblox")
local readExample = require("../readExample")
local smallestGame = require("./smallestGame")

local ALICE = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a player earns coins every minute, sees them, and spends them at the shop", function(expect)
        local world = Testing.createMemoryWorld()
        local a = createFakeRoblox(world, "server-a")
        a.run(smallestGame)
        a.join(ALICE)
        expect.equal(a.stat(ALICE, "Coins"), 0, "loaded, shown at the default")
        a.prompt(ALICE)
        expect.equal(a.stat(ALICE, "Coins"), 0, "too few coins: the purchase is refused, nothing changes")
        for _ = 1, 6 do
            a.minute()
        end
        expect.equal(a.stat(ALICE, "Coins"), 60, "10 coins a minute")
        a.prompt(ALICE)
        expect.equal(a.stat(ALICE, "Coins"), 10, "the shop took 50")
        a.leave(ALICE)
        world.advance(10)

        local b = createFakeRoblox(world, "server-b")
        b.run(smallestGame)
        b.join(ALICE)
        expect.equal(b.stat(ALICE, "Coins"), 10, "saved when the player left, loaded on the next server")
        expect.equal(world.failures, {})
    end)

    spec.test("the game the page shows stays small", function(expect)
        local shown = readExample("home/smallestGame") or ""
        local lines = 0
        for _, line in string.split(shown, "\n") do
            if string.match(line, "%S") ~= nil then
                lines += 1
            end
        end
        expect.truthy(lines > 10, "the shown part is read")
        expect.truthy(
            lines <= DocsFormat.SMALLEST_GAME_LINES,
            `the smallest game shows {lines} lines, over {DocsFormat.SMALLEST_GAME_LINES}: a call of the library got longer`
        )
    end)
end
