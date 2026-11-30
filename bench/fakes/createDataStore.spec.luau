local SpecTypes = require("../spec/SpecTypes")
local numberField = require("./numberField")
local runInWorld = require("../spec/runInWorld")

local STORE = "Spec"

return function(spec: SpecTypes.Spec)
    spec.test("UpdateAsync reruns the transform of the call that lost the race", function(expect)
        local calls: { [string]: number } = { A = 0, B = 0 }
        local world = runInWorld(1, function(world)
            world.faults.latency.min, world.faults.latency.max = 0.2, 0.2
            for _, name in { "A", "B" } do
                local server = world.addServer(name)
                server.spawn(function()
                    server.getDataStore(STORE):UpdateAsync("k", function(value)
                        calls[name] += 1
                        local count = numberField(value, "count", 0)
                        return { count = count + 1 }
                    end)
                end)
            end
        end)
        -- Both read before either wrote: one commits, the other finds the key changed and reruns.
        expect.equal(calls.A + calls.B, 3, "transform runs")
        expect.equal((world.backend.read(STORE, "k")), { count = 2 })
    end)

    spec.test("a frozen server's update is rerun on what was written meanwhile", function(expect)
        local seen: { unknown } = {}
        local world = runInWorld(1, function(world)
            world.faults.latency.min, world.faults.latency.max = 0.4, 0.4
            local a, b = world.addServer("A"), world.addServer("B")
            a.getDataStore(STORE):SetAsync("k", { owner = "A" })
            a.spawn(function()
                a.getDataStore(STORE):UpdateAsync("k", function(value)
                    table.insert(seen, value)
                    return { owner = "A", note = "late" }
                end)
            end)
            -- A read the key (0.1 s out), then freezes before the answer is back (0.2 s).
            world.sleep(0.15)
            a.freeze()
            b.getDataStore(STORE):SetAsync("k", { owner = "B" })
            world.sleep(60)
            a.thaw()
        end)
        expect.equal(seen, { { owner = "A" }, { owner = "B" } }, "values the transform saw")
        expect.equal((world.backend.read(STORE, "k")), { owner = "A", note = "late" })
    end)

    spec.test("a request that left a server commits even if the server crashes", function(expect)
        local world = runInWorld(1, function(world)
            world.faults.latency.min, world.faults.latency.max = 0.4, 0.4
            local a = world.addServer("A")
            local returned = false
            a.spawn(function()
                a.getDataStore(STORE):SetAsync("k", { saved = true })
                returned = true
            end)
            world.sleep(0.1)
            a.crash()
            world.sleep(5)
            expect.equal(returned, false, "the crashed server never saw the answer")
        end)
        expect.equal((world.backend.read(STORE, "k")), { saved = true })
    end)

    spec.test("a value is serialised at the call: later changes to the table do not reach the key", function(expect)
        local world = runInWorld(1, function(world)
            world.faults.latency.min, world.faults.latency.max = 1, 1
            local a = world.addServer("A")
            local set, update = { coins = 1 }, { coins = 1 }
            a.spawn(function()
                a.getDataStore(STORE):SetAsync("set", set)
            end)
            a.spawn(function()
                a.getDataStore(STORE):UpdateAsync("update", function()
                    return update
                end)
            end)
            world.sleep(0.3)
            -- The set is on its way (it lands at 0.5 s); the transform ran at 0.5 s, its write lands at 0.75 s.
            set.coins = 2
            world.sleep(0.3)
            update.coins = 2
        end)
        expect.equal((world.backend.read(STORE, "set")), { coins = 1 })
        expect.equal((world.backend.read(STORE, "update")), { coins = 1 })
    end)

    spec.test("an outage fails every call of the server it hits, and only that one", function(expect)
        runInWorld(1, function(world)
            local a, b = world.addServer("A"), world.addServer("B")
            local restore = world.faults.add({ kind = "error", server = "A" })
            expect.fails(function()
                a.getDataStore(STORE):SetAsync("k", { n = 1 })
            end, "A during the outage")
            b.getDataStore(STORE):SetAsync("k", { n = 2 })
            restore()
            expect.equal((a.getDataStore(STORE):GetAsync("k")), { n = 2 })
        end)
    end)

    spec.test("a committed error hides a write that happened", function(expect)
        local world = runInWorld(1, function(world)
            local a = world.addServer("A")
            world.faults.add({ kind = "committedError", op = "UpdateAsync", count = 1 })
            expect.fails(function()
                a.getDataStore(STORE):UpdateAsync("k", function()
                    return { n = 1 }
                end)
            end)
        end)
        expect.equal((world.backend.read(STORE, "k")), { n = 1 })
    end)

    spec.test("a value a data store cannot keep is refused before any request", function(expect)
        runInWorld(1, function(world)
            local store = world.addServer("A").getDataStore(STORE)
            expect.fails(function()
                store:SetAsync("k", { callback = function() end })
            end, "a function")
            expect.fails(function()
                store:SetAsync("", { n = 1 })
            end, "an empty key")
            expect.fails(function()
                store:SetAsync(string.rep("k", 51), { n = 1 })
            end, "a key over 50 characters")
        end)
    end)

    spec.test("latency follows the configured range and a delay rule adds to it", function(expect)
        runInWorld(1, function(world)
            local store = world.addServer("A").getDataStore(STORE)
            world.faults.latency.min, world.faults.latency.max = 1, 3
            local started = world.scheduler.now()
            store:GetAsync("k")
            local took = world.scheduler.now() - started
            expect.truthy(took >= 1 and took <= 3, "round trip of a read")
            world.faults.add({ kind = "delay", seconds = 10, count = 1 })
            started = world.scheduler.now()
            store:GetAsync("k")
            expect.truthy(world.scheduler.now() - started >= 11, "a delayed call")
        end)
    end)
end
