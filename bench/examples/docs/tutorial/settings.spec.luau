local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local createFakeRoblox = require("../createFakeRoblox")
local settings = require("./settings")

local ALICE = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a setting is read, changed and kept for the next visit", function(expect)
        local world = Testing.createMemoryWorld()
        local a = createFakeRoblox(world, "server-a")
        a.run(settings)
        a.join(ALICE)
        expect.equal(a.invoke(ALICE, "GetSettings"), { music = true }, "the default")
        a.fire(ALICE, "ToggleMusic")
        expect.equal(a.invoke(ALICE, "GetSettings"), { music = false })
        a.leave(ALICE)
        world.advance(10)

        local b = createFakeRoblox(world, "server-b")
        b.run(settings)
        b.join(ALICE)
        expect.equal(b.invoke(ALICE, "GetSettings"), { music = false })
        expect.equal(world.failures, {})
    end)
end
