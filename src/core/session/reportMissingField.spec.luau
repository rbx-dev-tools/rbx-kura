-- A stored record that lacks a nested field of the default, without `reconcile` (requirement A2):
-- refused as "MissingField", nothing written nor copied aside, and the developer is told how to fix
-- it. The `reconcile` question about a collection is asked in Studio and tests only.
local ServiceTypes = require("../services/ServiceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createStore = require("../store/createStore")

local USER_ID = 1234567890

type Settings = { audio: { music: boolean, sfx: boolean? } }

local OLD: Settings = { audio = { music = true } }
local NEW: Settings = { audio = { music = true, sfx = true } }

local function live(services: ServiceTypes.Services): ServiceTypes.Services
    local server = table.clone(services.server)
    server.testWorld = nil
    local copy = table.clone(services)
    copy.server = server
    return copy
end

-- A record saved by a build whose default had no `sfx`; its key.
local function seed(world: TestingTypes.MemoryWorld): (string, string)
    local older = createStore({ services = world.server("job-old"), storeName = "spec" })
    older.slice<<Settings>>({ key = "settings", default = OLD })
    local first = older.loadAsync(USER_ID)
    assert(first.ok, "the first load")
    assert(older.releaseAsync(first.value) == "Saved", "the first release")
    local name = older.nameOf(USER_ID)
    return name.store, name.key
end

return function(spec: SpecTypes.Spec)
    spec.test("refused as MissingField: nothing written, no copy, no corrupt signal", function(expect)
        local world = createMemoryWorld()
        local storeName, key = seed(world)
        local before = world.stored(storeName, key)

        local newer = createStore({ services = world.server("job-new"), storeName = "spec" })
        newer.slice<<Settings>>({ key = "settings", default = NEW })
        local corrupt = 0
        newer.signals.corrupt.connect(function()
            corrupt += 1
        end)
        local result = newer.loadAsync(USER_ID)
        expect.equal(if result.ok then "Loaded" else result.reason, "MissingField")
        expect.equal(if result.ok then nil else result.detail, "settings: audio.sfx is missing")
        expect.equal(world.stored(storeName, key), before, "nothing written")
        expect.equal(corrupt, 0)
        expect.equal(world.counts["records.corrupt"], nil, "no quarantine")
        local warning = world.warnings[1] or ""
        expect.truthy(string.find(warning, "settings: audio.sfx is missing", 1, true) ~= nil, warning)
        expect.truthy(string.find(warning, "reconcile = true", 1, true) ~= nil, warning)
        expect.truthy(string.find(warning, "migrations = {", 1, true) ~= nil, warning)
    end)

    spec.test("in a test world it raises once, with the text of the warning", function(expect)
        local world = createMemoryWorld()
        seed(world)
        local newer = createStore({ services = world.server("job-new"), storeName = "spec" })
        newer.slice<<Settings>>({ key = "settings", default = NEW })
        newer.loadAsync(USER_ID)
        newer.loadAsync(USER_ID)
        expect.equal(#world.warnings, 2, "warned at each refusal")
        expect.equal(#world.failures, 1, "raised once")
        local failure = world.failures[1] or ""
        -- The warning is the `LoadFailed` problem's line, which names the store and the key first.
        local told = string.match(world.warnings[1] or "", "%(MissingField%).*$") or "?"
        expect.truthy(string.find(world.warnings[1] or "", "LoadFailed spec/u1234567890: ", 1, true) == 1)
        expect.truthy(string.find(failure, told, 1, true) ~= nil, failure)
    end)

    spec.test("a live server warns and raises nothing", function(expect)
        local world = createMemoryWorld()
        seed(world)
        local newer = createStore({ services = live(world.server("job-new")), storeName = "spec" })
        newer.slice<<Settings>>({ key = "settings", default = NEW })
        local result = newer.loadAsync(USER_ID)
        expect.equal(if result.ok then "Loaded" else result.reason, "MissingField")
        expect.equal(#world.warnings, 1)
        expect.equal(world.failures, {})
    end)

    spec.test("a view refuses with the same reason", function(expect)
        local world = createMemoryWorld()
        seed(world)
        local newer = createStore({ services = world.server("job-new"), storeName = "spec" })
        newer.slice<<Settings>>({ key = "settings", default = NEW })
        local result = newer.viewAsync(USER_ID)
        expect.equal(if result.ok then "Viewed" else result.reason, "MissingField")
    end)

    spec.test("a missing field beside a wrong value stays Corrupt", function(expect)
        local world = createMemoryWorld()
        seed(world)
        local newer = createStore({ services = world.server("job-new"), storeName = "spec" })
        newer.slice({ key = "settings", default = { audio = { music = 1, sfx = true } } })
        local result = newer.loadAsync(USER_ID)
        expect.equal(if result.ok then "Loaded" else result.reason, "Corrupt")
    end)

    spec.test("the game's own validator gets the same reason", function(expect)
        local world = createMemoryWorld()
        seed(world)
        local newer = createStore({ services = world.server("job-new"), storeName = "spec" })
        newer.slice<<Settings>>({
            key = "settings",
            default = NEW,
            validate = function(value: unknown): boolean
                -- The old record has no `sfx`, and indexing it this way never raises.
                return (value :: Settings).audio.sfx ~= nil -- the shape this build stores
            end,
        })
        local result = newer.loadAsync(USER_ID)
        expect.equal(if result.ok then "Loaded" else result.reason, "MissingField")
    end)

    spec.test("the reconcile question is asked in tests and never on a live server", function(expect)
        local world = createMemoryWorld()
        local default = { owned = { starter = true } }
        local tested = createStore({ services = world.server("job-a"), storeName = "spec" })
        tested.slice({ key = "shop", default = default, reconcile = true })
        expect.equal(#world.warnings, 1)
        local warning = world.warnings[1] or ""
        expect.truthy(string.find(warning, "a collection a player can remove items from", 1, true) ~= nil, warning)
        local published = createStore({ services = live(world.server("job-b")), storeName = "spec" })
        published.slice({ key = "shop", default = default, reconcile = true })
        expect.equal(#world.warnings, 1)
    end)
end
