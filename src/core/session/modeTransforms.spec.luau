-- The `unlocked` mode against what it states (requirement C3): no owner and no lease, so a load
-- writes nothing and two servers hold the record at once; the last complete state written wins;
-- value never leaves; the modules that move value refuse to attach.
local PlayerDataTypes = require("../../PlayerDataTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TestingTypes = require("../../testing/TestingTypes")
local asTable = require("../../libraries/asTable")
local createInbox = require("../../modules/inbox/createInbox")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createPlayerData = require("../store/createPlayerData")
local createReceipts = require("../../modules/receipts/createReceipts")

type Settings = { music: boolean, volume: number }

local USER = 1234567890

type Server = {
    playerData: PlayerDataTypes.PlayerData,
    settings: PlayerDataTypes.Slice<Settings>,
    writes: () -> number,
}

-- An unlocked instance on a server of the world, counting the writes it sends.
local function startServer(services: ServiceTypes.Services): Server
    local writes = 0
    local get = services.dataStores.get
    services.dataStores.get = function(name: string): ServiceTypes.DataStore
        local store = get(name)
        return {
            UpdateAsync = function(_: ServiceTypes.DataStore, key: string, transform: ServiceTypes.Transform)
                writes += 1
                return store:UpdateAsync(key, transform)
            end,
            SetAsync = function(_: ServiceTypes.DataStore, key: string, value: unknown): string
                return store:SetAsync(key, value)
            end,
        }
    end
    local playerData = createPlayerData(services, { game = "spec", dataVersion = 1, mode = "unlocked" })
    local default: Settings = { music = true, volume = 5 }
    local settings = playerData.slice({ key = "settings", default = default })
    return {
        playerData = playerData,
        settings = settings,
        writes = function(): number
            return writes
        end,
    }
end

local function setVolume(server: Server, volume: number)
    local result = server.playerData.update(USER, server.settings, function(data: Settings): Settings?
        return { music = data.music, volume = volume }
    end)
    assert(result.ok, "the update was refused")
end

-- The volume the key holds.
local function storedVolume(world: TestingTypes.MemoryWorld, server: Server): number?
    local name = server.playerData.nameOf(USER)
    local record = asTable(world.stored(name.store, name.key))
    local data = asTable(record and record.data)
    local settings = asTable(data and data.settings)
    local volume = settings and settings.volume
    return if type(volume) == "number" then volume else nil
end

return function(spec: SpecTypes.Spec)
    spec.test("two servers hold the record at once, and the last complete state wins", function(expect)
        local world = createMemoryWorld()
        local a, b = startServer(world.server("a")), startServer(world.server("b"))
        expect.truthy(a.playerData.loadAsync(USER).ok, "a loads")
        expect.truthy(b.playerData.loadAsync(USER).ok, "b loads at once: there is no owner to wait for")
        expect.equal(a.writes() + b.writes(), 0, "a load writes nothing")
        expect.equal(a.playerData.exitsOpen(USER), false, "value never leaves")

        setVolume(a, 7)
        expect.equal(a.playerData.saveAsync(USER), "Saved")
        expect.equal(storedVolume(world, a), 7)
        setVolume(b, 9)
        expect.equal(b.playerData.saveAsync(USER), "Saved", "another server's write is no loss")
        expect.equal(storedVolume(world, a), 9)
        setVolume(a, 3)
        local session = a.playerData.host.sessionOf(a.playerData.host.recordOf(USER))
        assert(session ~= nil, "a still holds the record")
        expect.equal(a.playerData.releaseAsync(session), "Saved")
        expect.equal(storedVolume(world, a), 3, "the release writes the last complete state")
        expect.equal(b.playerData.read(USER, b.settings), { music = true, volume = 9 }, "b keeps its memory")
        expect.equal(world.failures, {})
    end)

    spec.test("a server that stops loses only what it had not saved", function(expect)
        local world = createMemoryWorld()
        local a = startServer(world.server("a"))
        a.playerData.loadAsync(USER)
        setVolume(a, 7)
        a.playerData.saveAsync(USER)
        setVolume(a, 8)
        world.stop("a")
        local b = startServer(world.server("b"))
        expect.truthy(b.playerData.loadAsync(USER).ok, "no lease to wait out")
        expect.equal(b.playerData.read(USER, b.settings), { music = true, volume = 7 })
    end)

    spec.test("the modules that move value refuse to attach", function(expect)
        local world = createMemoryWorld()
        local a = startServer(world.server("a"))
        local receipts = expect.fails(function()
            createReceipts(a.playerData)
        end)
        expect.truthy(string.find(receipts, "unlocked", 1, true) ~= nil, receipts)
        local inbox = expect.fails(function()
            createInbox(a.playerData)
        end)
        expect.truthy(string.find(inbox, "unlocked", 1, true) ~= nil, inbox)
    end)
end
