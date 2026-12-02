-- The small game the Studio scenarios play: one instance of the library over the ports of the
-- real engine, bound to the players with the library's own `bindPlayers`, with a coins slice of
-- value and a profile slice that holds a server-only secret. Coins are shown to every client in
-- the leaderstats, the profile never is.
--
-- The records go to the experience's data stores when Studio may reach them, and otherwise to a
-- memory world inside this server (docs/studio.md says what that leaves out). Either way, every
-- UpdateAsync passes through `slow`, which makes it wait before it is sent when a scenario asks.
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local StudioFormat = require("./StudioFormat")
local StudioTypes = require("./StudioTypes")
local TestingTypes = require("../../src/testing/TestingTypes")
local bindPlayers = require("../../src/core/store/bindPlayers")
local createMemoryWorld = require("../../src/testing/createMemoryWorld")
local createPlayerData = require("../../src/core/store/createPlayerData")

type Coins = StudioTypes.Coins
type Profile = StudioTypes.Profile

local NO_COINS: Coins = { balance = 0 }
local STUDIO_COINS: Coins = { balance = StudioFormat.STUDIO_COINS }
local NO_PROFILE: Profile = { visits = 0, secret = "" }

local function balanceOf(data: Coins): number
    return data.balance
end

-- Declared on the game's instance and again on every arrival instance.
local COINS_SLICE: PlayerDataTypes.SliceDefinition<Coins> = {
    key = "coins",
    default = NO_COINS,
    studio = STUDIO_COINS,
}
local PROFILE_SLICE: PlayerDataTypes.SliceDefinition<Profile> = { key = "profile", default = NO_PROFILE }

-- The data store port of `services`, each UpdateAsync made to wait `slow.seconds` first.
local function slowDown(services: ServiceTypes.Services, slow: { seconds: number, inFlight: number })
    local inner = services.dataStores
    local wait = services.tasks.wait
    local stores: { [string]: ServiceTypes.DataStore } = {}
    services.dataStores = {
        get = function(name: string): ServiceTypes.DataStore
            local known = stores[name]
            if known ~= nil then
                return known
            end
            local store = inner.get(name)
            local port: ServiceTypes.DataStore = {
                UpdateAsync = function(
                    _,
                    key: string,
                    transform: ServiceTypes.Transform
                ): (unknown, ServiceTypes.KeyInfo?)
                    slow.inFlight += 1
                    if slow.seconds > 0 then
                        wait(slow.seconds)
                    end
                    local ok, value, info = pcall(store.UpdateAsync, store, key, transform)
                    slow.inFlight -= 1
                    if not ok then
                        error(value, 0)
                    end
                    return value, info
                end,
                SetAsync = function(_, key: string, value: unknown): string
                    return store:SetAsync(key, value)
                end,
            }
            stores[name] = port
            return port
        end,
        getFresh = inner.getFresh,
    }
end

local function createTestGame(engine: StudioTypes.Engine, runId: string): StudioTypes.TestGame
    local services = engine.makeServices()
    local reachable = engine.reachDataStores()
    local storage: StudioTypes.Storage = if reachable then "real" else "memory"
    local world: TestingTypes.MemoryWorld? = nil
    if not reachable then
        local memory = createMemoryWorld(services.json)
        services.dataStores = memory.server(services.server.jobId).dataStores
        world = memory
    end
    local slow = { seconds = 0, inFlight = 0 }
    slowDown(services, slow)
    local startedAt = services.clocks.clock()

    local events: { StudioTypes.Event } = {}
    local function note(kind: StudioTypes.EventKind, id: PlayerDataTypes.Id, how: string)
        if type(id) == "number" then
            table.insert(events, { kind = kind, id = id, how = how, at = services.clocks.clock() })
        end
    end
    local players = services.players
    if players ~= nil then
        -- When each visit starts and ends, for the load and release times the verdicts report.
        local observe = players.observe
        players.observe = function(joined: (userId: number, left: (onLeft: () -> ()) -> ()) -> ()): () -> ()
            return observe(function(userId: number, left: (onLeft: () -> ()) -> ())
                note("joined", userId, "")
                joined(userId, function(onLeft: () -> ())
                    left(function()
                        note("left", userId, "")
                        onLeft()
                    end)
                end)
            end)
        end
        local kick = players.kick
        players.kick = function(userId: number, message: string)
            note("kicked", userId, message)
            kick(userId, message)
        end
    end

    local function build(over: ServiceTypes.Services, freezeValues: boolean?): PlayerDataTypes.PlayerData
        return createPlayerData({
            services = over,
            game = StudioFormat.GAME,
            dataVersion = StudioFormat.DATA_VERSION,
            testRun = runId,
            freezeValues = freezeValues,
        })
    end

    local playerData = build(services, nil)
    local coins = playerData.slice(COINS_SLICE)
    coins.total("coins", balanceOf)
    local profile = playerData.slice(PROFILE_SLICE)

    playerData.signals.loaded.connect(function(id: PlayerDataTypes.Id)
        note("loaded", id, "")
        local data = playerData.read(id, coins)
        if type(id) == "number" and data ~= nil then
            engine.publish(id, "Coins", data.balance)
        end
    end)
    playerData.signals.released.connect(function(id: PlayerDataTypes.Id, how: string)
        note("released", id, how)
    end)
    playerData.signals.sessionLost.connect(function(id: PlayerDataTypes.Id)
        note("lost", id, "")
    end)
    coins.changed(function(id: PlayerDataTypes.Id, new: Coins)
        if type(id) == "number" then
            engine.publish(id, "Coins", new.balance)
        end
    end)
    bindPlayers(playerData, {
        loadFailed = "Your data could not be loaded.",
        sessionLost = "You joined another server.",
    })

    local function makeArrival(freezeValues: boolean?): PlayerDataTypes.PlayerData
        local other = engine.makeServices()
        if world ~= nil then
            other.dataStores = world.server(other.server.jobId).dataStores
        end
        local arrival = build(other, freezeValues)
        arrival.slice(COINS_SLICE).total("coins", balanceOf)
        arrival.slice(PROFILE_SLICE)
        return arrival
    end

    return {
        playerData = playerData,
        services = services,
        coins = coins,
        profile = profile,
        storage = storage,
        slow = slow,
        events = events,
        makeArrival = makeArrival,
        memoryWorld = world,
        startedAt = startedAt,
    }
end

return createTestGame
