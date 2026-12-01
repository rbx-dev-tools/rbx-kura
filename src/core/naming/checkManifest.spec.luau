-- Requirement N5, scenario "name version changed": the manifest of store names is checked at start.
-- A name missing from it while others are there is reported, and in production the start fails
-- unless the configuration acknowledges the reset.
local NamingFormat = require("./NamingFormat")
local PlayerData = require("../..")
local PlayerDataTypes = require("../../PlayerDataTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local Testing = require("../../testing")
local asTable = require("../../libraries/asTable")

local USER_ID = 1234567890

type Start = {
    playerData: PlayerDataTypes.PlayerData,
    services: ServiceTypes.Services,
    joined: () -> boolean,
}

-- One server of the game, with a players port that has one player waiting to join.
local function startServer(world: Testing.MemoryWorld, job: string, config: PlayerDataTypes.Config): Start
    local services = world.server(job)
    local observed = false
    services.players = {
        observe = function(_: (userId: number, left: (onLeft: () -> ()) -> ()) -> ()): () -> ()
            observed = true
            return function() end
        end,
        kick = function(_: number, _: string) end,
    }
    return {
        playerData = PlayerData.createPlayerData(services, config),
        services = services,
        joined = function(): boolean
            return observed
        end,
    }
end

local function listed(world: Testing.MemoryWorld, environment: string): { string }
    local stored = world.stored("mygame." .. NamingFormat.MANIFEST_KIND, NamingFormat.MANIFEST_KEY)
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
    spec.test("in production a new data version fails the start until the reset is stated", function(expect)
        local world = Testing.createMemoryWorld()
        local first = startServer(world, "a", { game = "mygame", dataVersion = 1, environment = "production" })
        PlayerData.bindPlayers(first.playerData, first.services, { loadFailed = "x", sessionLost = "y" })
        expect.truthy(first.joined(), "the first start lists its names and binds the players")
        expect.equal(listed(world, "production"), { "mygame.player.prod.v1", "mygame.world.prod.v1" })
        expect.equal(first.playerData.checkManifestAsync(), { outcome = "Known", changed = false })

        local renamed = startServer(world, "b", { game = "mygame", dataVersion = 2, environment = "production" })
        expect.fails(function()
            PlayerData.bindPlayers(renamed.playerData, renamed.services, { loadFailed = "x", sessionLost = "y" })
        end)
        expect.equal(renamed.joined(), false, "no player is loaded on a start that failed")
        expect.equal(#listed(world, "production"), 2, "nothing written")
        expect.truthy(#world.warnings > 0, "reported")

        local stated = startServer(world, "c", {
            game = "mygame",
            dataVersion = 2,
            environment = "production",
            acknowledgedReset = 2,
        })
        PlayerData.bindPlayers(stated.playerData, stated.services, { loadFailed = "x", sessionLost = "y" })
        expect.truthy(stated.joined())
        expect.equal(#listed(world, "production"), 4, "the new names are listed")
    end)

    spec.test("outside production a changed name is reported and listed, and the start goes on", function(expect)
        local world = Testing.createMemoryWorld()
        local first = startServer(world, "a", { game = "mygame", dataVersion = 1, environment = "test" })
        expect.equal(first.playerData.checkManifestAsync(), { outcome = "Added", changed = false })
        local renamed = startServer(world, "b", { game = "mygame", dataVersion = 2, environment = "test" })
        local warnings = #world.warnings
        expect.equal(renamed.playerData.checkManifestAsync(), { outcome = "Added", changed = true })
        expect.equal(#world.warnings, warnings + 1, "reported")
        expect.equal(listed(world, "production"), {}, "each environment is listed apart")
    end)

    spec.test("a tester's store is listed with the others", function(expect)
        local world = Testing.createMemoryWorld()
        local server = startServer(world, "a", {
            game = "mygame",
            dataVersion = 1,
            environment = "test",
            testers = { [USER_ID] = { dataVersion = 9 } },
        })
        server.playerData.checkManifestAsync()
        expect.equal(
            listed(world, "test"),
            { "mygame.player.test.v1", "mygame.player.test.v9", "mygame.world.test.v1" }
        )
    end)

    spec.test("in production a tester override and a second place are additions, never a refusal", function(expect)
        local world = Testing.createMemoryWorld()
        local live = startServer(world, "a", { game = "mygame", dataVersion = 1, environment = "production" })
        expect.equal(live.playerData.checkManifestAsync().outcome, "Added")
        -- A QA account is given a fresh profile on the live configuration.
        local tester = startServer(world, "b", {
            game = "mygame",
            dataVersion = 1,
            environment = "production",
            testers = { [USER_ID] = { dataVersion = 2 } },
        })
        PlayerData.bindPlayers(tester.playerData, tester.services, { loadFailed = "x", sessionLost = "y" })
        expect.truthy(tester.joined(), "the start goes on")
        expect.equal(
            listed(world, "production"),
            { "mygame.player.prod.v1", "mygame.player.prod.v2", "mygame.world.prod.v1" }
        )
        -- The second place of the universe names its stores by place.
        local placed =
            startServer(world, "c", { game = "mygame", dataVersion = 1, environment = "production", place = 2 })
        expect.equal(placed.playerData.checkManifestAsync(), { outcome = "Added", changed = false })
        -- A new data version of that place is still a rename of it.
        local renamed =
            startServer(world, "d", { game = "mygame", dataVersion = 3, environment = "production", place = 2 })
        expect.equal(renamed.playerData.checkManifestAsync(), { outcome = "Refused", changed = true })
    end)

    spec.test("a manifest that cannot be read is tried again, then left unchecked", function(expect)
        local world = Testing.createMemoryWorld()
        local server = startServer(world, "a", { game = "mygame", dataVersion = 1, environment = "production" })
        world.setOutage(true)
        local seen: { value: unknown } = { value = nil }
        server.services.tasks.spawn(function()
            seen.value = server.playerData.checkManifestAsync()
        end)
        expect.equal(seen.value, nil, "waits between its tries")
        world.advance(120)
        expect.equal(seen.value, { outcome = "Unchecked", changed = false })
        local warning = world.warnings[#world.warnings]
        expect.truthy(string.find(warning, "could not be read (", 1, true) ~= nil, "with why: " .. warning)
        expect.truthy(string.find(warning, "(no answer)", 1, true) == nil, "the error of the store: " .. warning)
    end)
end
