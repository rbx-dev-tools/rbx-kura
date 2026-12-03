local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local asTable = require("../../../../src/libraries/asTable")
local eggCounter = require("./eggCounter")

return function(spec: SpecTypes.Spec)
    spec.test("the players of two servers add to one counter, and neither overwrites the other", function(expect)
        local world = Testing.createMemoryWorld()
        local function start(job: string, userId: number)
            local store = Kura.createStore({ services = world.server(job), storeName = "mygame" })
            local counter = eggCounter(store)
            expect.truthy(store.loadAsync(userId).ok)
            return counter
        end
        local a = start("a", 1234567890)
        local b = start("b", 1234567891)
        a.eggHatched(1234567890)
        a.eggHatched(1234567890)
        b.eggHatched(1234567891)
        world.advance(7)
        local stored: { [unknown]: unknown } = asTable(world.stored("mygame.shared-counter", "weggs")) or {}
        expect.equal(stored.data, { count = 3 }, "the page's stored excerpt")
        world.advance(31)
        expect.equal(a.eggsHatched(), 3)
        expect.equal(world.failures, {})
    end)
end
