local CoreRunFormat = require("./CoreRunFormat")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local SpecTypes = require("../spec/SpecTypes")
local WorldTypes = require("../sim/WorldTypes")
local createBenchServices = require("../adapters/createBenchServices")
local createWire = require("./createWire")
local runInWorld = require("../spec/runInWorld")

local STORE, KEY = "wire-spec", "k"

-- Runs `body` as a thread of one simulated server, over its ports.
local function onServer(body: (services: ServiceTypes.Services) -> ())
    runInWorld(1, function(world: WorldTypes.World)
        local server = world.addServer("one")
        local done = false
        server.spawn(function()
            body(createBenchServices(server))
            done = true
        end)
        while not done and world.scheduler.now() < 60 do
            world.sleep(0.5)
        end
        server.crash()
    end)
end

local function add(store: ServiceTypes.DataStore): unknown
    return (
        store:UpdateAsync(KEY, function(value: unknown)
            return (if type(value) == "number" then value else 0) + 1, nil, nil
        end)
    )
end

return function(spec: SpecTypes.Spec)
    spec.test("an untouched key goes through as it is", function(expect)
        onServer(function(services)
            local wire = createWire(services)
            local store = wire.services.dataStores.get(STORE)
            expect.equal(add(store), 1)
            expect.equal(add(store), 2)
            expect.equal((wire.services.dataStores.getFresh(STORE, KEY)), 2)
            expect.equal(wire.raised(STORE, KEY), 0)
        end)
    end)

    spec.test("a cut key raises and nothing is sent, until the wire is back", function(expect)
        onServer(function(services)
            local wire = createWire(services)
            local store = wire.services.dataStores.get(STORE)
            add(store)
            wire.cut(STORE, KEY, true)
            local message = expect.fails(function()
                add(store)
            end)
            expect.truthy(string.find(message, CoreRunFormat.CUT_ERROR, 1, true), message)
            expect.fails(function()
                wire.services.dataStores.getFresh(STORE, KEY)
            end, "a read of a cut key")
            expect.equal((services.dataStores.getFresh(STORE, KEY)), 1, "nothing was written meanwhile")
            wire.cut(STORE, KEY, false)
            expect.equal(add(store), 2)
        end)
    end)

    spec.test("a planned call lands and then raises, once", function(expect)
        onServer(function(services)
            local wire = createWire(services)
            local store = wire.services.dataStores.get(STORE)
            wire.plan(STORE, KEY, { { kind = "landThenRaise", seconds = 0 } })
            local message = expect.fails(function()
                add(store)
            end)
            expect.truthy(string.find(message, CoreRunFormat.LANDED_ERROR, 1, true), message)
            expect.equal((services.dataStores.getFresh(STORE, KEY)), 1, "the write landed")
            expect.equal(wire.raised(STORE, KEY), 1)
            expect.equal(add(store), 2, "the next call is left alone")
        end)
    end)

    spec.test("the steps of a plan are taken in order, one a call, and a hold takes its time", function(expect)
        onServer(function(services)
            local wire = createWire(services)
            local store = wire.services.dataStores.get(STORE)
            wire.plan(STORE, KEY, { { kind = "landThenRaise", seconds = 0 }, { kind = "hold", seconds = 3 } })
            expect.fails(function()
                add(store)
            end)
            local before = services.clocks.clock()
            expect.equal(add(store), 2)
            expect.truthy(services.clocks.clock() - before >= 3, "held back three seconds")
            expect.equal(wire.raised(STORE, KEY), 1)
        end)
    end)
end
