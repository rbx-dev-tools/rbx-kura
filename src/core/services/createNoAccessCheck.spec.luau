-- Requirement A18, `storage = "roblox"` in Studio with no access to the data stores: the load
-- ends at once with "ReadFailed" and the cause, the player is sent away, nothing is written, the
-- manifest check gives up, one warning says how to fix it. An outage is retried as before.
local KuraTypes = require("../../KuraTypes")
local ServiceTypes = require("./ServiceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local StoreTypes = require("../store/StoreTypes")
local TestingTypes = require("../../testing/TestingTypes")
local bindPlayers = require("../store/bindPlayers")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createNoAccessCheck = require("./createNoAccessCheck")
local createPlayersPort = require("../../testing/createPlayersPort")
local createStore = require("../store/createStore")

local USER = 1234567890
local READ =
    "502: API Services rejected request with error. Error code: 7 Reason: Studio access to APIs is not allowed."
local WRITE = "403: Cannot write to DataStore from studio if API access is not enabled."
local OUTAGE = "502: API Services rejected request with error. HTTP 500 (Internal Server Error)"
local MESSAGES: StoreTypes.PlayerMessages = { loadFailed = "no data", sessionLost = "moved" }

type Calls = { reads: number, writes: number }

-- A Studio server whose reads raise `read` and whose writes raise `write`, nil to answer.
local function studio(world: TestingTypes.MemoryWorld, read: string?, write: string?): (KuraTypes.Store, Calls)
    local services = world.server("studio-1")
    local inner = services.dataStores
    local calls: Calls = { reads = 0, writes = 0 }
    services.server.isStudio = true
    services.dataStores = {
        get = function(name: string): ServiceTypes.DataStore
            local dataStore = inner.get(name)
            return {
                UpdateAsync = function(
                    _,
                    key: string,
                    transform: ServiceTypes.Transform
                ): (unknown, ServiceTypes.KeyInfo?)
                    calls.writes += 1
                    if write ~= nil then
                        error(write, 0)
                    end
                    return dataStore:UpdateAsync(key, transform)
                end,
                SetAsync = function(_, key: string, value: unknown): string
                    return dataStore:SetAsync(key, value)
                end,
            }
        end,
        getFresh = function(name: string, key: string): (unknown, ServiceTypes.KeyInfo?)
            calls.reads += 1
            if read ~= nil then
                error(read, 0)
            end
            return inner.getFresh(name, key)
        end,
    }
    local store = createStore({ services = services, storeName = "spec", storage = "roblox" })
    store.slice({ key = "coins", default = { balance = 0 } })
    return store, calls
end

local function fixWarnings(world: TestingTypes.MemoryWorld): number
    local count = 0
    for _, warning in world.warnings do
        if string.find(warning, "Enable Studio Access to API Services", 1, true) ~= nil then
            count += 1
        end
    end
    return count
end

return function(spec: SpecTypes.Spec)
    spec.test("only Studio takes the refusal for a permanent one, and warns once", function(expect)
        local warnings: { string } = {}
        local function warn(message: string)
            table.insert(warnings, message)
        end
        expect.equal(createNoAccessCheck("live", warn)(READ), nil)
        local check = createNoAccessCheck("studio", warn)
        expect.equal(check(OUTAGE), nil)
        expect.equal(#warnings, 0)
        expect.equal(check(READ), "Studio API access is off")
        expect.equal(check(WRITE), "Studio API access is off")
        expect.equal(#warnings, 1)
    end)

    spec.test("a refused read ends the load at once, with its cause, and writes nothing", function(expect)
        local world = createMemoryWorld()
        local store, calls = studio(world, READ, WRITE)
        local answer: KuraTypes.Result<KuraTypes.Session>? = nil
        store.host.services.tasks.spawn(function()
            answer = store.loadAsync(USER)
        end)
        world.advance(0.5)
        local result = answer
        expect.truthy(result ~= nil and not result.ok, "ended in well under a second")
        if result ~= nil and not result.ok then
            expect.equal(result.reason, "ReadFailed")
            expect.equal(result.detail, "Studio API access is off")
        end
        expect.equal(calls.reads, 1)
        expect.equal(calls.writes, 0)
        expect.equal(fixWarnings(world), 1)
    end)

    spec.test("a refused write ends the load at once too", function(expect)
        local world = createMemoryWorld()
        local store, calls = studio(world, nil, WRITE)
        local result = store.loadAsync(USER)
        expect.equal(if result.ok then "ok" else result.reason, "ReadFailed")
        expect.equal(calls.writes, 1)
    end)

    spec.test("bindPlayers sends the player away, the manifest check gives up at once", function(expect)
        local world = createMemoryWorld()
        local store, calls = studio(world, READ, WRITE)
        local services = store.host.services
        local players = createPlayersPort(services.tasks.spawn)
        services.players = players.port
        bindPlayers(store, MESSAGES)
        players.join(USER)
        world.advance(0.5)
        expect.equal(players.kicks, { `{USER} no data` })
        expect.equal(calls.writes, 1, "the one try of the manifest, and no write of a record")
        expect.equal(fixWarnings(world), 1, "one warning for the manifest and the load")
        local name = store.nameOf(USER)
        expect.equal(world.stored(name.store, name.key), nil)
    end)

    spec.test("an outage is retried as before", function(expect)
        local world = createMemoryWorld()
        local store, calls = studio(world, OUTAGE, nil)
        local answer: KuraTypes.Result<KuraTypes.Session>? = nil
        store.host.services.tasks.spawn(function()
            answer = store.loadAsync(USER)
        end)
        world.advance(30)
        expect.equal(answer, nil, "still trying")
        expect.truthy(calls.reads > 3)
        world.advance(200)
        local result = answer
        expect.equal(if result == nil or result.ok then "ok" else result.reason, "Timeout")
        expect.equal(fixWarnings(world), 0)
    end)
end
