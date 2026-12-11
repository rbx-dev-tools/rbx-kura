-- The fault kinds added after the first three, through the data stores of a world: `lateCommit`
-- and `rerunTransform` (`DataStoreTypes.FaultKind`). The first three are specified with the data
-- store itself (`createDataStore.spec.luau`).
local DataStoreTypes = require("./DataStoreTypes")
local SpecTypes = require("../spec/SpecTypes")
local asTable = require("../../src/libraries/asTable")
local numberField = require("./numberField")
local runInWorld = require("../spec/runInWorld")

local STORE = "Spec"

return function(spec: SpecTypes.Spec)
    spec.test("a late commit raises, then lands after a later write of the same server", function(expect)
        local ran = runInWorld(1, function(world)
            world.faults.latency.min, world.faults.latency.max = 0.2, 0.2
            world.faults.lateness.min, world.faults.lateness.max = 5, 5
            world.cache.lifetime.max = 0
            local a = world.addServer("A")
            local store = a.getDataStore(STORE)
            store:SetAsync("k", { n = 1 })
            world.faults.add({ kind = "lateCommit", op = "SetAsync", server = "A", count = 1 })
            local started = world.scheduler.now()
            expect.fails(function()
                store:SetAsync("k", { n = 2 })
            end, "the call that is hit")
            expect.near(world.scheduler.now() - started, 0.2, 0.001, "raises after its round trip")
            expect.equal((store:GetAsync("k")), { n = 1 }, "nothing landed yet")
            store:SetAsync("k", { n = 3 })
            expect.equal((store:GetAsync("k")), { n = 3 }, "a later write lands first")
            world.sleep(6)
            expect.equal((store:GetAsync("k")), { n = 2 }, "then the late copy of the old one")
        end)
        local hits = 0
        for _, event in ran.history.events do
            if event.kind == "fault" and event.detail == "lateCommit" then
                hits += 1
            end
        end
        expect.equal(hits, 1, "the hit is in the history")
    end)

    spec.test("a late UpdateAsync runs its transform again on what the key holds when it lands", function(expect)
        local seen: { unknown } = {}
        local ran = runInWorld(1, function(world)
            world.faults.latency.min, world.faults.latency.max = 0.2, 0.2
            world.faults.lateness.min, world.faults.lateness.max = 5, 5
            world.cache.lifetime.max = 0
            local a = world.addServer("A")
            local store = a.getDataStore(STORE)
            local function add(value: unknown): unknown
                table.insert(seen, value)
                return { count = numberField(value, "count", 0) + 1 }
            end
            store:SetAsync("k", { count = 1 })
            world.faults.add({ kind = "lateCommit", op = "UpdateAsync", count = 1 })
            expect.fails(function()
                store:UpdateAsync("k", add)
            end, "the call that is hit")
            store:UpdateAsync("k", add)
            expect.equal((store:GetAsync("k")), { count = 2 }, "the next call lands first")
            world.sleep(6)
        end)
        expect.equal(seen, { { count = 1 }, { count = 1 }, { count = 2 } }, "the late transform ran again")
        expect.equal((ran.backend.read(STORE, "k")), { count = 3 }, "on top of the later write")
    end)

    spec.test("a late UpdateAsync whose transform cancels on the newer value writes nothing", function(expect)
        local ran = runInWorld(1, function(world)
            world.faults.lateness.min, world.faults.lateness.max = 5, 5
            local store = world.addServer("A").getDataStore(STORE)
            -- A save guarded by a revision, as write 2 of the core is (requirement E2).
            local function save(revision: number): DataStoreTypes.Transform
                return function(value: unknown, _info: DataStoreTypes.KeyInfo?): ...unknown
                    if numberField(value, "revision", 0) >= revision then
                        return nil
                    end
                    return { revision = revision }
                end
            end
            world.faults.failNext("UpdateAsync", "k", "late")
            expect.fails(function()
                store:UpdateAsync("k", save(1))
            end, "the old save")
            store:UpdateAsync("k", save(2))
            world.sleep(6)
        end)
        expect.equal((ran.backend.read(STORE, "k")), { revision = 2 }, "the old save did not put revision 1 back")
    end)

    spec.test("a late write lands though its server crashed", function(expect)
        local ran = runInWorld(1, function(world)
            world.faults.latency.min, world.faults.latency.max = 2, 2
            world.faults.lateness.min, world.faults.lateness.max = 3, 3
            local a = world.addServer("A")
            world.faults.add({ kind = "lateCommit", op = "SetAsync", count = 1 })
            a.spawn(function()
                a.getDataStore(STORE):SetAsync("k", { n = 1 })
            end)
            -- The request reaches the service at 1 s, and lands 3 s later.
            world.sleep(0.5)
            a.crash()
            world.sleep(3)
            expect.equal((world.backend.read(STORE, "k")), nil, "nothing yet")
            world.sleep(5)
        end)
        expect.equal((ran.backend.read(STORE, "k")), { n = 1 })
    end)

    spec.test("a transform run again on the same value: its first result is dropped", function(expect)
        local seen: { unknown } = {}
        local ran = runInWorld(1, function(world)
            local store = world.addServer("A").getDataStore(STORE)
            store:SetAsync("k", { count = 1 })
            world.faults.add({ kind = "rerunTransform", count = 1 })
            local runs = 0
            store:UpdateAsync("k", function(value)
                runs += 1
                table.insert(seen, numberField(value, "count", 0))
                -- The extra run changes its copy in place: the run that counts must not see it.
                local fields = asTable(value)
                if fields ~= nil then
                    fields.count = 100
                end
                return { count = runs }
            end)
        end)
        expect.equal(seen, { 1, 1 }, "two runs, each on its own copy of the same value")
        expect.equal((ran.backend.read(STORE, "k")), { count = 2 }, "the second run is the one written")
    end)
end
