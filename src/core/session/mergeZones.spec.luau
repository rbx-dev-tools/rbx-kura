-- The zones of the plug-ins in the writes of the owner (design 4.2, 11.1), on simulated services.
local PlayerDataTypes = require("../../PlayerDataTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local asTable = require("../../libraries/asTable")
local createCoinsGame = require("../../testing/createCoinsGame")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createNotesPlugin = require("../../testing/createNotesPlugin")
local createPlayerData = require("../store/createPlayerData")
local readRecord = require("../record/readRecord")

local USER = 1234567890
local STORE, KEY = "spec.player.test.v1", "u1234567890"

local function zonesOf(world: TestingTypes.MemoryWorld): { [string]: unknown }
    local record = readRecord(world.stored(STORE, KEY))
    return if record ~= nil then record.zones else {}
end

-- Sets one entry of a zone of the stored record, as a write of another server would.
local function put(world: TestingTypes.MemoryWorld, zone: string, key: string, value: unknown)
    local stored = asTable(world.stored(STORE, KEY))
    local meta = stored and asTable(stored.meta)
    if stored == nil or meta == nil then
        error("no record to write into")
    end
    local entries: { [unknown]: unknown } = asTable(meta[zone]) or {}
    entries[key] = value
    meta[zone] = entries
    world.put(STORE, KEY, stored)
end

local function sessionOf(playerData: PlayerDataTypes.PlayerData): PlayerDataTypes.Session
    local session = playerData.host.sessionOf(playerData.host.recordOf(USER))
    if session == nil then
        error("no session is held")
    end
    return session
end

return function(spec: SpecTypes.Spec)
    spec.test("the zones of a plug-in are written inside the save, and the rest is carried", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        createNotesPlugin(game.playerData)
        expect.truthy(game.playerData.loadAsync(USER).ok)
        -- A zone of a module this server does not load, written by another build.
        put(world, "orders", "o1", "thaw")
        local host = game.playerData.host
        local session = sessionOf(game.playerData)
        host.setZone(session, "notes", { first = true })
        expect.equal(game.playerData.saveAsync(USER), "Saved")
        expect.equal(
            zonesOf(world),
            {
                clock = { sessions = 1, holder = { session = "a#1", place = 1234567890, since = 1800000000 } },
                notes = { first = true },
                orders = { o1 = "thaw" },
            }
        )
        expect.equal(host.zone(session, "notes"), { first = true })
    end)

    spec.test("a third-party zone is fused by the owner's save, never taken from memory", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        local plugin = createNotesPlugin(game.playerData)
        game.playerData.loadAsync(USER)
        local host = game.playerData.host
        local session = sessionOf(game.playerData)
        put(world, "mail", "m1", "hello")
        host.setZone(session, "mail", { forged = "from memory" })
        expect.equal(game.playerData.saveAsync(USER), "Saved")
        expect.equal(zonesOf(world).mail, { m1 = "hello" }, "what another server added is kept")
        expect.equal(plugin.saves[#plugin.saves].mail, { m1 = "hello" }, "and afterSave is shown it")
        -- The owner marks the entry as read: the write that carries the mark removes the entry.
        put(world, "mail", "m2", "again")
        host.setZone(session, "read", { m1 = true })
        expect.equal(game.playerData.saveAsync(USER), "Saved")
        expect.equal(zonesOf(world).mail, { m2 = "again" })
        expect.equal(zonesOf(world).read, { m1 = true }, "in the same write as its mark")
    end)

    spec.test("a save carries the zones of the instant it left, saveAsync those after its call", function(expect)
        local world = createMemoryWorld()
        local services = world.server("a")
        -- Writes wait until the spec lets them go, so a save can be in flight.
        local parked: { thread } = {}
        local holding = false
        local inner = services.dataStores.get
        services.dataStores.get = function(name: string): ServiceTypes.DataStore
            local store = inner(name)
            return {
                UpdateAsync = function(
                    _,
                    key: string,
                    transform: ServiceTypes.Transform
                ): (unknown, ServiceTypes.KeyInfo?)
                    if holding then
                        table.insert(parked, coroutine.running())
                        coroutine.yield()
                    end
                    return store:UpdateAsync(key, transform)
                end,
                SetAsync = function(_, key: string, value: unknown): string
                    return store:SetAsync(key, value)
                end,
            }
        end
        local function land()
            local thread = table.remove(parked, 1)
            if thread ~= nil then
                coroutine.resume(thread)
            end
        end
        local playerData = createPlayerData(services, { game = "spec", dataVersion = 1, environment = "test" })
        local plugin = createNotesPlugin(playerData)
        playerData.loadAsync(USER)
        local host = playerData.host
        local session = sessionOf(playerData)

        holding = true
        host.setZone(session, "notes", { n = 1 })
        local outcomes: { PlayerDataTypes.SaveOutcome } = {}
        coroutine.wrap(function()
            table.insert(outcomes, host.save(session))
        end)()
        -- The first save is in flight with n = 1. The next one is asked for with n = 2 in memory.
        host.setZone(session, "notes", { n = 2 })
        coroutine.wrap(function()
            table.insert(outcomes, playerData.saveAsync(USER))
        end)()
        host.setZone(session, "notes", { n = 3 })
        land()
        expect.equal(zonesOf(world).notes, { n = 1 }, "the snapshot of the first save")
        expect.equal(plugin.saves[1].notes, { n = 1 }, "afterSave is given that snapshot, not live memory")
        expect.equal(outcomes, { "Saved" })
        land()
        expect.equal(outcomes, { "Saved", "Saved" })
        expect.equal(zonesOf(world).notes, { n = 3 }, "taken when its call left, after it was asked for")
    end)

    spec.test("a write that fails changes no zone, and the plug-ins are told", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "a")
        local plugin = createNotesPlugin(game.playerData)
        game.playerData.loadAsync(USER)
        local host = game.playerData.host
        local session = sessionOf(game.playerData)
        host.setZone(session, "notes", { n = 1 })
        world.failNext("UpdateAsync", KEY, "before")
        expect.equal(game.playerData.saveAsync(USER), "Unknown")
        expect.equal(zonesOf(world).notes, nil)
        expect.equal(plugin.saves[#plugin.saves].outcome, "Unknown")
        world.failNext("UpdateAsync", KEY, "after")
        expect.equal(game.playerData.saveAsync(USER), "Unknown")
        expect.equal(zonesOf(world).notes, { n = 1 }, "it landed and raised")
        expect.equal(game.playerData.saveAsync(USER), "Saved")
        expect.equal(plugin.saves[#plugin.saves].outcome, "Saved")
    end)
end
