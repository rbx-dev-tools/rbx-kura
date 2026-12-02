-- Requirement A18 in Studio with Studio API access off (design 29.2), the owner's decision of
-- 2026-12-02: with `storage = "roblox"` there is no probe and no switch to memory, a load is
-- refused, and through `bindPlayers` the player is sent away with the `loadFailed` message while
-- nothing is written; with `"auto"` the probe selects memory stores, announced, and the player
-- plays. The port raises on every call the text measured in Studio (requirements, section 0).
local KuraTypes = require("../../KuraTypes")
local ServiceTypes = require("./ServiceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local StorageFormat = require("./StorageFormat")
local StoreFormat = require("../store/StoreFormat")
local TestingTypes = require("../../testing/TestingTypes")
local bindPlayers = require("../store/bindPlayers")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createPlayersPort = require("../../testing/createPlayersPort")
local createStore = require("../store/createStore")

type Coins = { balance: number }

local USER = 1234567890
local REFUSED =
    "502: API Services rejected request with error. Error code: 7 Reason: Studio access to APIs is not allowed."

-- A Studio server whose data stores raise `REFUSED` on every call, counted.
type Studio = { services: ServiceTypes.Services, calls: number, players: TestingTypes.PlayersStage }

local function studioOf(world: TestingTypes.MemoryWorld): Studio
    local services = world.server("studio-1")
    services.server.isStudio = true
    local studio: Studio = { services = services, calls = 0, players = createPlayersPort(services.tasks.spawn) }
    services.players = studio.players.port
    local function refuse()
        studio.calls += 1
        error(REFUSED, 0)
    end
    services.dataStores = {
        get = function(_: string): ServiceTypes.DataStore
            return {
                UpdateAsync = function(_, _: string, _: ServiceTypes.Transform): (unknown, ServiceTypes.KeyInfo?)
                    refuse()
                    return nil, nil
                end,
                SetAsync = function(_, _: string, _: unknown): string
                    refuse()
                    return ""
                end,
                RemoveAsync = function(_, _: string): (unknown, ServiceTypes.KeyInfo?)
                    refuse()
                    return nil, nil
                end,
            }
        end,
        getFresh = function(_: string, _: string): (unknown, ServiceTypes.KeyInfo?)
            refuse()
            return nil, nil
        end,
    }
    return studio
end

local function start(studio: Studio, storage: "auto" | "roblox"): KuraTypes.Store
    local store = createStore({ services = studio.services, storeName = "spec", storage = storage })
    store.slice<<Coins>>({ key = "coins", default = { balance = 0 } })
    return store
end

local function memoryWarnings(world: TestingTypes.MemoryWorld): number
    local count = 0
    for _, warning in world.warnings do
        if string.find(warning, "memory stores in use", 1, true) ~= nil then
            count += 1
        end
    end
    return count
end

return function(spec: SpecTypes.Spec)
    spec.test("the measured text is one the probe reads as no access", function(expect)
        expect.truthy(string.find(REFUSED, StorageFormat.NO_ACCESS[1].text, 1, true) ~= nil)
    end)

    spec.test("storage = roblox in Studio with no access: no probe, no memory, the load refused", function(expect)
        local world = createMemoryWorld()
        local studio = studioOf(world)
        local store = start(studio, "roblox")
        expect.equal(studio.calls, 0, "no probe")
        expect.equal(store.storage(), "roblox")
        local result: KuraTypes.Result<KuraTypes.Session>? = nil
        studio.services.tasks.spawn(function()
            result = store.loadAsync(USER)
        end)
        world.advance(200)
        local answered = result
        expect.truthy(answered ~= nil and not answered.ok, "the load is refused")
        -- A permanent error is not retried: the load is refused with `ReadFailed`, its detail the cause.
        expect.equal(if answered ~= nil and not answered.ok then answered.reason else nil, "ReadFailed")
        expect.equal(if answered ~= nil and not answered.ok then answered.detail else nil, "Studio API access is off")
        expect.equal(store.storage(), "roblox", "never switched to memory")
        expect.equal(memoryWarnings(world), 0)
        expect.equal(world.stored("spec", "u1234567890"), nil, "nothing written")
    end)

    spec.test("through bindPlayers the player is sent away with loadFailed and nothing is written", function(expect)
        local world = createMemoryWorld()
        local studio = studioOf(world)
        local store = start(studio, "roblox")
        local bound = false
        studio.services.tasks.spawn(function()
            bindPlayers(store, nil)
            bound = true
        end)
        -- The manifest cannot be read: tried again, then left unchecked, and the start goes on.
        world.advance(120)
        expect.truthy(bound, "the start went on")
        studio.players.join(USER)
        world.advance(200)
        expect.equal(studio.players.kicks, { `{USER} {StoreFormat.LOAD_FAILED_MESSAGE}` })
        expect.equal(world.stored("spec", "u1234567890"), nil, "no record")
        expect.equal(world.stored("kura.manifest", "manifest"), nil, "no manifest")
        expect.equal(store.storage(), "roblox")
        expect.equal(memoryWarnings(world), 0)
    end)

    spec.test("storage = auto in the same Studio: memory stores, announced, and the player plays", function(expect)
        local world = createMemoryWorld()
        local studio = studioOf(world)
        local store = start(studio, "auto")
        expect.equal(studio.calls, 1, "one probing read")
        expect.equal(store.storage(), "memory")
        expect.equal(memoryWarnings(world), 1, "announced")
        studio.services.tasks.spawn(function()
            bindPlayers(store, nil)
        end)
        world.advance(1)
        studio.players.join(USER)
        world.advance(10)
        expect.equal(studio.players.kicks, {})
        expect.truthy(store.sessionOf(USER) ~= nil, "loaded from memory")
        expect.equal(world.stored("spec", "u1234567890"), nil, "nothing reached Roblox's data stores")
        expect.equal(studio.calls, 1, "every later call went to memory")
    end)
end
