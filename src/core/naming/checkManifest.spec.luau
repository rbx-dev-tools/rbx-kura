-- Requirement N5, scenario "name version changed": the manifest of store names is checked at start.
-- A store name missing from it while others are there is reported, and on a live server the start
-- fails unless `acknowledgedReset` names the new store name.
local Kura = require("../..")
local KuraTypes = require("../../KuraTypes")
local NamingFormat = require("./NamingFormat")
local ServiceTypes = require("../services/ServiceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local Testing = require("../../testing")
local asTable = require("../../libraries/asTable")

local USER_ID = 1234567890

type Start = {
    store: KuraTypes.Store,
    services: ServiceTypes.Services,
    joined: () -> boolean,
}

-- One server of the game, with a players port that has one player waiting to join.
-- `live`: the server says it is neither Studio nor the test world, as a live server does.
local function startServer(world: Testing.MemoryWorld, job: string, config: KuraTypes.Config, live: boolean?): Start
    local services = world.server(job)
    if live then
        services.server.testWorld = nil
    end
    local observed = false
    services.players = {
        observe = function(_: (userId: number, left: (onLeft: () -> ()) -> ()) -> ()): () -> ()
            observed = true
            return function() end
        end,
        kick = function(_: number, _: string) end,
    }
    local given = table.clone(config)
    given.services = services
    return {
        store = Kura.createStore(given),
        services = services,
        joined = function(): boolean
            return observed
        end,
    }
end

local function listed(world: Testing.MemoryWorld, environment: string): { string }
    local stored = world.stored(NamingFormat.MANIFEST_STORE, NamingFormat.MANIFEST_KEY)
    local names: { string } = {}
    local fields = asTable(stored)
    local byEnvironment = if fields ~= nil then asTable(fields.names) else nil
    local inEnvironment: { [unknown]: unknown } = (
        if byEnvironment ~= nil then asTable(byEnvironment[environment]) else nil
    ) or {}
    for name in inEnvironment do
        table.insert(names, tostring(name))
    end
    table.sort(names)
    return names
end

return function(spec: SpecTypes.Spec)
    spec.test("on a live server a new store name fails the start until the reset is stated", function(expect)
        local world = Testing.createMemoryWorld()
        local first = startServer(world, "a", { storeName = "PlayerData" }, true)
        Kura.bindPlayersAsync(first.store, { loadFailed = "x", sessionLost = "y" })
        expect.truthy(first.joined(), "the first start lists its name and binds the players")
        expect.equal(listed(world, "live"), { "PlayerData" })
        expect.equal(first.store.checkManifestAsync(), { outcome = "Known", changed = false })

        local renamed = startServer(world, "b", { storeName = "PlayerData2" }, true)
        expect.fails(function()
            Kura.bindPlayersAsync(renamed.store, { loadFailed = "x", sessionLost = "y" })
        end)
        expect.equal(renamed.joined(), false, "no player is loaded on a start that failed")
        expect.equal(listed(world, "live"), { "PlayerData" }, "nothing written")
        expect.truthy(#world.warnings > 0, "reported")

        -- A reset that names another store name states nothing.
        local other = startServer(world, "c", { storeName = "PlayerData2", acknowledgedReset = "PlayerData3" }, true)
        expect.equal(other.store.checkManifestAsync(), { outcome = "Refused", changed = true })

        local stated = startServer(world, "d", { storeName = "PlayerData2", acknowledgedReset = "PlayerData2" }, true)
        Kura.bindPlayersAsync(stated.store, { loadFailed = "x", sessionLost = "y" })
        expect.truthy(stated.joined())
        expect.equal(listed(world, "live"), { "PlayerData", "PlayerData2" }, "the new name is listed")
    end)

    spec.test("Studio and the test world report and list a changed name, and the start goes on", function(expect)
        local world = Testing.createMemoryWorld()
        local first = startServer(world, "a", { storeName = "mygame" })
        expect.equal(first.store.checkManifestAsync(), { outcome = "Added", changed = false })
        local renamed = startServer(world, "b", { storeName = "mygame2" })
        local warnings = #world.warnings
        expect.equal(renamed.store.checkManifestAsync(), { outcome = "Added", changed = true })
        expect.equal(#world.warnings, warnings + 1, "reported")
        expect.equal(listed(world, "test"), { "mygame", "mygame2" })
        expect.equal(listed(world, "live"), {}, "each environment is listed apart")
        -- The names a test or Studio wrote never stop a live server.
        local live = startServer(world, "c", { storeName = "PlayerData" }, true)
        expect.equal(live.store.checkManifestAsync(), { outcome = "Added", changed = false })
    end)

    spec.test("a tester override changes no store name", function(expect)
        local world = Testing.createMemoryWorld()
        local server = startServer(world, "a", {
            storeName = "mygame",
            testers = { [USER_ID] = { tester = "qa" } },
        }, true)
        expect.equal(server.store.checkManifestAsync(), { outcome = "Added", changed = false })
        expect.equal(listed(world, "live"), { "mygame" })
    end)

    spec.test("a manifest that cannot be read is tried again, then left unchecked", function(expect)
        local world = Testing.createMemoryWorld()
        local server = startServer(world, "a", { storeName = "mygame" })
        world.setOutage(true)
        local seen: { value: unknown } = { value = nil }
        server.services.tasks.spawn(function()
            seen.value = server.store.checkManifestAsync()
        end)
        expect.equal(seen.value, nil, "waits between its tries")
        world.advance(120)
        expect.equal(seen.value, { outcome = "Unchecked", changed = false })
        local warning = world.warnings[#world.warnings]
        expect.truthy(string.find(warning, "could not be read (", 1, true) ~= nil, "with why: " .. warning)
        expect.truthy(string.find(warning, "(no answer)", 1, true) == nil, "the error of the store: " .. warning)
    end)
end
