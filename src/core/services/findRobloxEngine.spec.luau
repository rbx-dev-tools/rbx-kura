-- The engine found by the library itself (design 3.1): none in Lune, and every call that builds
-- the services raises the same clear error there, naming the way out.
local Kura = require("../..")
local ServiceFormat = require("./ServiceFormat")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local findRobloxEngine = require("./findRobloxEngine")
local hostOf = require("../store/hostOf")
local testing = require("../../testing")

return function(spec: SpecTypes.Spec)
    spec.test("Lune has no Roblox engine: the globals read as nil", function(expect)
        expect.equal(findRobloxEngine(), nil)
    end)

    spec.test("with no engine and no services, the instance is refused with the way out", function(expect)
        local refused = expect.fails(function()
            Kura.createStore({ storeName = "spec" })
        end)
        expect.equal(refused, ServiceFormat.NO_ENGINE)
        expect.truthy(string.find(refused, "pass `services`", 1, true) ~= nil, refused)
        expect.equal(
            expect.fails(function()
                Kura.createRobloxServices()
            end),
            ServiceFormat.NO_ENGINE,
            "createRobloxServices with no engine"
        )
    end)

    spec.test("services given in the options are the instance's, and bindPlayersAsync takes them", function(expect)
        local world = testing.createMemoryWorld()
        local services = world.server("server-a")
        local store = Kura.createStore({ services = services, storeName = "spec" })
        expect.equal(hostOf(store).services.players, services.players, "the players of the services given")
        store.slice({ key = "coins", default = { balance = 0 } })
        Kura.bindPlayersAsync(store)
        world.players("server-a").join(1234567890)
        expect.truthy(store.sessionOf(1234567890) ~= nil, "loaded with no messages given")
    end)
end
