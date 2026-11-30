local InboxTypes = require("../../src/modules/inbox/InboxTypes")
local SpecTypes = require("../spec/SpecTypes")
local StandinFormat = require("./StandinFormat")
local StandinTypes = require("./StandinTypes")
local WorldTypes = require("../sim/WorldTypes")
local createStandin = require("./createStandin")
local readRecord = require("../../src/core/record/readRecord")
local runInWorld = require("../spec/runInWorld")
local tryCall = require("../../src/modules/inbox/tryCall")

local STORE = StandinFormat.PLAYER_STORE

-- A host with one slice, a counter that only goes up or down by what it is given.
local function host(world: WorldTypes.World, name: string): StandinTypes.Standin
    local standin = createStandin(world.addServer(name), world)
    standin.slice({
        key = "purse",
        default = 0,
        totals = {
            coins = function(data: unknown): number
                return if type(data) == "number" then data else 0
            end,
        },
    })
    standin.operation({
        name = "Purse.add",
        slice = "purse",
        run = function(data: unknown, args: unknown): (unknown, unknown)
            if type(data) ~= "number" or type(args) ~= "number" or data + args < 0 then
                return nil, "NotEnough"
            end
            return data + args, nil
        end,
    })
    return standin
end

-- Runs `body` in a fresh world and stops every server whatever it did.
local function inWorld(seed: number, body: (world: WorldTypes.World) -> ())
    local problem: string? = nil
    runInWorld(seed, function(world: WorldTypes.World)
        problem = tryCall(function()
            body(world)
        end)
        for _, server in world.servers do
            server.crash()
        end
    end)
    if problem ~= nil then
        error(problem, 0)
    end
end

return function(spec: SpecTypes.Spec)
    spec.test("a record is loaded, saved and released, and its epoch only goes up", function(expect)
        inWorld(1, function(world)
            local a = host(world, "A")
            local session = a.load(1001)
            assert(session ~= nil, "no session")
            expect.equal(session.record, "player/u1001")
            expect.equal(a.read(1001, "purse"), 0, "the default of the slice")
            expect.truthy(a.apply(1001, "Purse.add", 5).ok, "applied")
            expect.equal(a.apply(1001, "Purse.add", -9).reason, "Refused")
            expect.equal(a.apply(1001, "Purse.none", 1).reason, "UnknownOperation")
            expect.equal(a.save(session), "Saved")
            local held = readRecord((world.backend.read(STORE, "u1001")))
            assert(held ~= nil, "no held")
            expect.equal(held.data.purse, 5)
            expect.equal(held.meta.owner.sessionId, session.sessionId)
            expect.equal(held.meta.owner.epoch, 1)
            expect.equal(a.release(session), "Saved")
            expect.equal(a.read(1001, "purse"), nil, "no session, no data")
            expect.equal(a.save(session), "NotOwned", "a session that ended writes nothing")

            local again = a.load(1001)
            assert(again ~= nil, "no again")
            expect.truthy(again.sessionId ~= session.sessionId, "a session id is never reused")
            expect.equal(a.read(1001, "purse"), 5)
            local reloaded = readRecord((world.backend.read(STORE, "u1001")))
            expect.equal(reloaded and reloaded.meta.owner.epoch, 2)
        end)
    end)

    spec.test("a holder that stays still is taken over, and its writes are then refused", function(expect)
        inWorld(2, function(world)
            local a, b = host(world, "A"), host(world, "B")
            local old = a.load(1001)
            assert(old ~= nil, "no old")
            a.apply(1001, "Purse.add", 5)
            a.save(old)
            local server = world.findServer("A")
            assert(server ~= nil, "no server")
            server.freeze()
            local started = world.scheduler.now()
            local taken = b.load(1001)
            assert(taken ~= nil, "no taken")
            local waited = world.scheduler.now() - started
            expect.truthy(waited >= StandinFormat.TAKEOVER_SECONDS, `taken after {waited} seconds`)
            expect.equal(b.read(1001, "purse"), 5)

            server.thaw()
            expect.equal(a.exitsOpen(1001), false, "its lease ran out while it was frozen")
            expect.equal(a.apply(1001, "Purse.add", -1).reason, "Frozen", "no value leaves a stale server")
            expect.truthy(a.apply(1001, "Purse.add", 1).ok, "the player keeps playing")
            local ended: { string } = {}
            a.host.ended(function(session: InboxTypes.Session)
                table.insert(ended, session.sessionId)
            end)
            expect.equal(a.save(old), "NotOwned")
            expect.equal(ended, { old.sessionId })
            expect.equal(a.host.isHeld(old), false)
            local stored = readRecord((world.backend.read(STORE, "u1001")))
            expect.equal(stored and stored.data.purse, 5, "what the stale server did is dropped")
        end)
    end)

    spec.test("a save that cannot land freezes value until one lands", function(expect)
        inWorld(3, function(world)
            local a = host(world, "A")
            local session = a.load(1001)
            assert(session ~= nil, "no session")
            a.apply(1001, "Purse.add", 5)
            expect.equal(a.exitsOpen(1001), true)
            world.faults.failNext("UpdateAsync", "u1001", "after")
            expect.equal(a.save(session), "Unknown", "it landed, and the call raised")
            expect.equal(a.exitsOpen(1001), false)
            expect.equal(a.save(session), "Saved")
            expect.equal(a.exitsOpen(1001), true)
        end)
    end)

    spec.test("the zones of a plug-in are merged in every save, and the others are kept", function(expect)
        inWorld(4, function(world)
            local a = host(world, "A")
            local saves: { InboxTypes.SaveOutcome } = {}
            local loadedWith: { [string]: unknown } = {}
            a.host.register({
                name = "notes",
                zones = { "notes" },
                merge = function(_: string, stored: unknown, memory: unknown, _: InboxTypes.SaveContext): unknown
                    return { stored = stored, memory = memory }
                end,
                afterSave = function(_, outcome: InboxTypes.SaveOutcome)
                    table.insert(saves, outcome)
                end,
                resolveOnLoad = function(_, seen: { [string]: unknown }): boolean
                    loadedWith = seen
                    return true
                end,
            })
            world.backend.write(STORE, "u1001", {
                format = 1,
                data = { other = "kept" },
                meta = { owner = { epoch = 3, renewCount = 0 }, migrations = {}, notes = "old", future = { 1, 2 } },
            }, nil, "spec", "SetAsync")
            local session = a.load(1001)
            assert(session ~= nil, "no session")
            expect.equal(loadedWith, { notes = "old", future = { 1, 2 } })
            expect.equal(a.host.zone(session, "notes"), "old", "memory starts as the key held it")
            a.host.setZone(session, "notes", "new")
            expect.equal(a.save(session), "Saved")
            expect.equal(saves, { "Saved" })
            local stored = readRecord((world.backend.read(STORE, "u1001")))
            assert(stored ~= nil, "no stored")
            expect.equal(stored.zones.notes, { stored = "old", memory = "new" })
            expect.equal(stored.zones.future, { 1, 2 }, "a zone no plug-in owns is carried through")
            expect.equal(stored.data.other, "kept", "and so is a slice this build does not declare")
        end)
    end)
end
