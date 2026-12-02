-- `storage = "readOnly"` (design 35.3, requirement A18): the real records are loaded from the data
-- stores, a record another server holds loads at once, and nothing is ever written there: no
-- lease, no save, no release. Changes live in memory and are dropped with the server. Refused on
-- a live server, as `memory` is.
local KuraTypes = require("../../KuraTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local asTable = require("../../libraries/asTable")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createStore = require("../store/createStore")
local releasedCopy = require("../record/releasedCopy")

type Coins = { balance: number }

local USER = 1234567890

-- What a write of another session would change: the data, the holder and its epoch, the last
-- session that wrote, and the server that wrote.
local function writtenBy(value: unknown): { [string]: unknown }
    local function field(from: unknown, name: string): unknown
        local fields = asTable(from)
        return if fields ~= nil then fields[name] else nil
    end
    local meta = field(value, "meta")
    return {
        data = field(value, "data"),
        holder = field(field(meta, "owner"), "sessionId"),
        epoch = field(field(meta, "owner"), "epoch"),
        session = field(field(meta, "lastSession"), "session"),
        server = field(field(meta, "written"), "server"),
    }
end

local function declare(store: KuraTypes.Store): KuraTypes.Slice<Coins>
    return store.slice<<Coins>>({ key = "coins", default = { balance = 0 } })
end

return function(spec: SpecTypes.Spec)
    spec.test("the real record loads at once, and nothing is ever written to the data stores", function(expect)
        local world = createMemoryWorld()
        -- A live game holds the record, with 5 coins saved.
        local live = createStore({ services = world.server("live"), storeName = "spec" })
        local liveCoins = declare(live)
        expect.truthy(live.loadAsync(USER).ok)
        liveCoins.update(USER, function(data)
            return { balance = data.balance + 5 }
        end)
        expect.equal(live.saveAsync(USER), "Saved")
        local before = writtenBy(world.stored("spec", "u1234567890"))
        local manifest = world.stored("kura.manifest", "manifest")

        -- A Studio session reads it, changes it, saves it and leaves.
        local services = world.server("studio")
        services.server.isStudio = true
        local warnings = #world.warnings
        local studio = createStore({ services = services, storeName = "spec", storage = "readOnly" })
        local coins = declare(studio)
        expect.equal(studio.storage(), "readOnly")
        expect.equal(#world.warnings, warnings + 1, "announced once")
        expect.truthy(string.find(world.warnings[#world.warnings], "never written", 1, true) ~= nil)
        local loaded = studio.loadAsync(USER)
        expect.truthy(loaded.ok, "loads at once, the holder neither asked nor waited for")
        expect.equal(studio.read(USER, coins), { balance = 5 })
        coins.update(USER, function(data)
            return { balance = data.balance + 100 }
        end)
        expect.equal(studio.read(USER, coins), { balance = 105 }, "the change lives in memory")
        expect.equal(studio.saveAsync(USER), "Saved")
        studio.checkManifestAsync()
        if loaded.ok then
            expect.equal(studio.releaseAsync(loaded.value), "Saved")
        end
        world.advance(60)

        -- The live holder keeps renewing; every write since is its own, at the same epoch.
        expect.equal(writtenBy(world.stored("spec", "u1234567890")), before, "no lease, no save, no release written")
        expect.equal(world.stored("kura.manifest", "manifest"), manifest, "the manifest is not written either")
        expect.equal(live.read(USER, liveCoins), { balance = 5 }, "the live holder kept its record")
        expect.truthy(live.sessionOf(USER) ~= nil, "and still holds it")
    end)

    spec.test("a record that does not exist starts from the defaults, in memory only", function(expect)
        local world = createMemoryWorld()
        local services = world.server("studio")
        services.server.isStudio = true
        local studio = createStore({ services = services, storeName = "spec", storage = "readOnly" })
        local coins = declare(studio)
        expect.truthy(studio.loadAsync(USER).ok)
        expect.equal(studio.read(USER, coins), { balance = 0 })
        expect.equal(studio.saveAsync(USER), "Saved")
        expect.equal(world.stored("spec", "u1234567890"), nil)
    end)

    spec.test("readOnly is refused on a live server, as memory is", function(expect)
        local world = createMemoryWorld()
        local services = world.server("live")
        services.server.testWorld = nil
        expect.fails(function()
            createStore({ services = services, storeName = "spec", storage = "readOnly" })
        end)
        expect.fails(function()
            createStore({ services = services, storeName = "spec", storage = "memory" })
        end)
    end)

    spec.test("the copy put in memory holds no holder, no lease and no request", function(expect)
        local stored = {
            format = 2,
            data = { coins = { balance = 5 } },
            meta = {
                owner = { sessionId = "job#1", epoch = 3, renewCount = 9, lease = 30 },
                release = { target = "job#1", targetEpoch = 3, by = "other#2" },
            },
        }
        expect.equal(releasedCopy(stored), {
            format = 2,
            data = { coins = { balance = 5 } },
            meta = { owner = { epoch = 3, renewCount = 9 } },
        })
        expect.equal(stored.meta.owner.sessionId, "job#1", "the value given is not changed")
        expect.equal(releasedCopy("not a record"), "not a record")
    end)
end
