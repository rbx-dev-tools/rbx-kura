-- `Kura.internal.hostOf`: the one way from a store to its host.
local Kura = require("../..")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createStore = require("./createStore")
local watchPlugins = require("../../testing/watchPlugins")

return function(spec: SpecTypes.Spec)
    spec.test("each store has its own host, and shows no member for it", function(expect)
        local world = createMemoryWorld()
        local first = createStore({ services = world.server("a"), storeName = "game" })
        local second = createStore({ services = world.server("b"), storeName = "game" })
        local host = Kura.internal.hostOf(first)
        expect.truthy(host == Kura.internal.hostOf(first), "the same host each time")
        expect.truthy(host == Kura.internal.hostOf(table.clone(first)), "a clone keeps it")
        expect.truthy(host ~= Kura.internal.hostOf(second), "one per instance")
        expect.equal(rawget((first :: unknown) :: { [string]: unknown }, "host"), nil)
        local watched = watchPlugins(first)
        expect.truthy(Kura.internal.hostOf(watched) ~= host, "a watched store records on its own host")
    end)

    spec.test("a value that is not a store raises a plain error", function(expect)
        for _, value in { {}, 1, "store" } :: { unknown } do
            local ok, raised = pcall(Kura.internal.hostOf, value)
            expect.equal(ok, false)
            expect.truthy(string.find(tostring(raised), "not a store of this library", 1, true) ~= nil)
        end
        expect.equal((pcall(Kura.internal.hostOf, nil)), false)
    end)
end
