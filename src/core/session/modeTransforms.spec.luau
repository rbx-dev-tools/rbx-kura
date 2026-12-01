-- The `unlocked` mode against what it states (requirement C3): no owner and no lease, so a load
-- writes nothing and two servers hold the record at once; the last complete state written wins;
-- value never leaves; the modules that move value refuse to attach.
local ControlTypes = require("../control/ControlTypes")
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
type Keybinds = { jump: string }

local USER = 1234567890

type Server = {
    playerData: PlayerDataTypes.PlayerData,
    settings: PlayerDataTypes.Slice<Settings>,
    keybinds: PlayerDataTypes.Slice<Keybinds>,
    writes: () -> number,
}

-- An instance on a server of the world, unlocked unless told, counting the writes it sends.
local function startServer(services: ServiceTypes.Services, mode: ControlTypes.Mode?): Server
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
    local playerData = createPlayerData(services, { game = "spec", dataVersion = 1, mode = mode or "unlocked" })
    local default: Settings = { music = true, volume = 5 }
    local settings = playerData.slice({ key = "settings", default = default })
    local keys: Keybinds = { jump = "Space" }
    local keybinds = playerData.slice({ key = "keybinds", default = keys })
    return {
        playerData = playerData,
        settings = settings,
        keybinds = keybinds,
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

local function setJump(server: Server, jump: string)
    local result = server.playerData.update(USER, server.keybinds, function(_: Keybinds): Keybinds?
        return { jump = jump }
    end)
    assert(result.ok, "the update was refused")
end

-- The jump key the record holds.
local function storedJump(world: TestingTypes.MemoryWorld, server: Server): string?
    local name = server.playerData.nameOf(USER)
    local record = asTable(world.stored(name.store, name.key))
    local data = asTable(record and record.data)
    local keybinds = asTable(data and data.keybinds)
    local jump = keybinds and keybinds.jump
    return if type(jump) == "string" then jump else nil
end

-- The session of the record on a server, which a release takes.
local function sessionOn(server: Server): PlayerDataTypes.Session
    local session = server.playerData.host.sessionOf(server.playerData.host.recordOf(USER))
    assert(session ~= nil, "the server holds the record")
    return session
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
    -- A quick hop: the new server reads the key before the old one's last save lands. Each server
    -- writes only what it changed, so neither erases the other (C3), on a first visit or not.
    for _, firstVisit in { true, false } do
        local visit = if firstVisit then "on a first visit" else "on a record that exists"
        spec.test(`a quick hop keeps the changes of both servers, {visit}`, function(expect)
            local world = createMemoryWorld()
            local a, b = startServer(world.server("a")), startServer(world.server("b"))
            expect.truthy(a.playerData.loadAsync(USER).ok, "a loads")
            if not firstVisit then
                setVolume(a, 6)
                expect.equal(a.playerData.saveAsync(USER), "Saved")
            end
            setVolume(a, 7)
            setJump(a, "A")
            expect.truthy(b.playerData.loadAsync(USER).ok, "b reads before a's last save")
            expect.equal(a.playerData.releaseAsync(sessionOn(a)), "Saved", "a leaves")
            expect.equal(storedVolume(world, a), 7)
            setJump(b, "B")
            expect.equal(b.playerData.saveAsync(USER), "Saved")
            expect.equal(storedVolume(world, b), 7, "b never changed the settings: a's change stays")
            expect.equal(storedJump(world, b), "B", "both changed the keybinds: the last write wins")
            -- The next renewal of b writes its change again, and still not the settings it only read.
            world.advance(120)
            expect.equal(storedVolume(world, b), 7)
            expect.equal(world.failures, {})
        end)
    end

    spec.test("an unlocked instance never takes nor writes a record of the session mode", function(expect)
        local world = createMemoryWorld()
        local owner = startServer(world.server("a"), "session")
        expect.truthy(owner.playerData.loadAsync(USER).ok, "the session instance loads")
        setVolume(owner, 8)
        expect.equal(owner.playerData.saveAsync(USER), "Saved")
        local other = startServer(world.server("b"))
        local loaded = other.playerData.loadAsync(USER)
        expect.equal(loaded.ok, false)
        expect.equal(if loaded.ok then nil else loaded.reason, "OtherMode")
        expect.equal(other.writes(), 0)
        expect.equal(owner.playerData.releaseAsync(sessionOn(owner)), "Saved")
        expect.equal(
            if other.playerData.loadAsync(USER).ok then "loaded" else "refused",
            "refused",
            "a released record of the session mode holds value all the same"
        )
    end)
end
