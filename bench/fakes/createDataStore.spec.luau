local SpecTypes = require("../spec/SpecTypes")
local numberField = require("./numberField")
local runInWorld = require("../spec/runInWorld")

local STORE = "Spec"

return function(spec: SpecTypes.Spec)
    spec.test("UpdateAsync reruns the transform of the call that lost the race", function(expect)
        local calls: { [string]: number } = { A = 0, B = 0 }
        local ran = runInWorld(1, function(world)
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
        expect.equal((ran.backend.read(STORE, "k")), { count = 2 })
    end)

    spec.test("a frozen server's update is rerun on what was written meanwhile", function(expect)
        local seen: { unknown } = {}
        local ran = runInWorld(1, function(world)
            world.faults.latency.min, world.faults.latency.max = 0.4, 0.4
            -- No cache: A must ask the service, and freeze while the answer travels.
            world.cache.lifetime.max = 0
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
        expect.equal((ran.backend.read(STORE, "k")), { owner = "A", note = "late" })
    end)

    spec.test("a server reads its own cached value for a few seconds, at no cost and in no time", function(expect)
        runInWorld(1, function(world)
            world.cache.lifetime.min, world.cache.lifetime.max = 4, 4
            local a, b = world.addServer("A"), world.addServer("B")
            a.getDataStore(STORE):SetAsync("k", { n = 1 })
            b.getDataStore(STORE):SetAsync("k", { n = 2 })

            local budget, started = a.budget.available("GetAsync"), world.scheduler.now()
            expect.equal((a.getDataStore(STORE):GetAsync("k")), { n = 1 }, "A still reads what it wrote")
            expect.equal(world.scheduler.now(), started, "without a request")
            expect.equal(a.budget.available("GetAsync"), budget, "and without drawing on its budget")
            expect.equal((b.getDataStore(STORE):GetAsync("k")), { n = 2 }, "B reads its own write")

            world.sleep(4.1)
            expect.equal((a.getDataStore(STORE):GetAsync("k")), { n = 2 }, "past the cache, A asks the service")
            expect.truthy(a.budget.available("GetAsync") < budget + 4.2, "which is a request")
        end)
    end)

    spec.test("a read with UseCache = false goes past the cache, as a request", function(expect)
        runInWorld(1, function(world)
            world.cache.lifetime.min, world.cache.lifetime.max = 4, 4
            world.faults.latency.min, world.faults.latency.max = 0.2, 0.2
            local a, b = world.addServer("A"), world.addServer("B")
            a.getDataStore(STORE):SetAsync("k", { n = 1 })
            b.getDataStore(STORE):SetAsync("k", { n = 2 })

            local sent, started = a.requests(), world.scheduler.now()
            expect.equal((a.getDataStore(STORE):GetAsync("k")), { n = 1 }, "the cached read is stale")
            expect.equal(a.requests(), sent, "and sends nothing")
            expect.equal((a.getFresh(STORE, "k")), { n = 2 }, "the fresh read sees B's write")
            expect.equal(a.requests(), sent + 1, "with one request")
            expect.near(world.scheduler.now() - started, 0.2, 0.001, "and a round trip")
            expect.equal((a.getDataStore(STORE):GetAsync("k")), { n = 2 }, "and it replaced the cached value")

            world.faults.add({ kind = "error", op = "GetAsync", server = "A", count = 1 })
            expect.fails(function()
                a.getFresh(STORE, "k")
            end, "a fresh read fails like any request")
        end)
    end)

    spec.test("a transform first given a stale cached value is run again before anything commits", function(expect)
        local seen: { unknown } = {}
        local ran = runInWorld(1, function(world)
            world.cache.lifetime.min, world.cache.lifetime.max = 4, 4
            local a, b = world.addServer("A"), world.addServer("B")
            a.getDataStore(STORE):SetAsync("k", { count = 1 })
            b.getDataStore(STORE):SetAsync("k", { count = 10 })
            a.getDataStore(STORE):UpdateAsync("k", function(value)
                table.insert(seen, value)
                return { count = numberField(value, "count", 0) + 1 }
            end)
        end)
        expect.equal(seen, { { count = 1 }, { count = 10 } }, "the cached value, then the service's")
        expect.equal((ran.backend.read(STORE, "k")), { count = 11 }, "B's write was not lost")
    end)

    spec.test("with a lifetime of zero the cache is off", function(expect)
        runInWorld(1, function(world)
            world.cache.lifetime.max = 0
            local a, b = world.addServer("A"), world.addServer("B")
            a.getDataStore(STORE):SetAsync("k", { n = 1 })
            b.getDataStore(STORE):SetAsync("k", { n = 2 })
            expect.equal((a.getDataStore(STORE):GetAsync("k")), { n = 2 })
        end)
    end)

    spec.test("a store given a cache lifetime of its own keeps its values that long, others do not", function(expect)
        runInWorld(1, function(world)
            world.cache.lifetime.min, world.cache.lifetime.max = 1, 1
            world.cache.stores.Long = { min = 8, max = 8 }
            local a, b = world.addServer("A"), world.addServer("B")
            for _, name in { STORE, "Long" } do
                a.getDataStore(name):SetAsync("k", { n = 1 })
                b.getDataStore(name):SetAsync("k", { n = 2 })
            end
            world.sleep(5)
            expect.equal((a.getDataStore("Long"):GetAsync("k")), { n = 1 }, "the long store still serves its cache")
            expect.equal((a.getDataStore(STORE):GetAsync("k")), { n = 2 }, "the other asks the service")
        end)
    end)

    spec.test("UpdateAsync draws on the budgets when it commits, once, and not when it cancels", function(expect)
        runInWorld(1, function(world)
            world.faults.latency.min, world.faults.latency.max = 0, 0
            local a = world.addServer("A")
            local store = a.getDataStore(STORE)
            local function budgets(): { number }
                return {
                    a.budget.available("UpdateAsync"),
                    a.budget.available("SetIncrementAsync"),
                    a.budget.available("GetAsync"),
                }
            end
            store:SetAsync("k", { n = 1 })
            local before = budgets()
            store:UpdateAsync("k", function()
                return nil
            end)
            store:UpdateAsync("k", function()
                error("the transform failed")
            end)
            expect.equal(budgets(), before, "a cancelled call and a transform that throws cost nothing")
            store:UpdateAsync("k", function()
                return { n = 2 }
            end)
            -- The key was just written, so the update ran on the cache: a write, and no read.
            expect.equal(budgets(), { before[1], before[2] - 1, before[3] }, "a commit on a cached key: a write")
        end)
    end)

    spec.test("each call draws the counters run gh-48810381598 saw fall (Q9)", function(expect)
        runInWorld(1, function(world)
            world.faults.latency.min, world.faults.latency.max = 0, 0
            local a = world.addServer("A")
            local store = a.getDataStore(STORE)
            local function budgets(): { number }
                return {
                    a.budget.available("GetAsync"),
                    a.budget.available("UpdateAsync"),
                    a.budget.available("SetIncrementAsync"),
                }
            end
            local before = budgets()
            store:GetAsync("read")
            expect.equal(budgets(), { before[1] - 1, before[2] - 1, before[3] }, "a read: both read counters")
            before = budgets()
            store:SetAsync("written", { n = 1 })
            expect.equal(budgets(), { before[1], before[2], before[3] - 1 }, "a write: the write counter")
            before = budgets()
            store:UpdateAsync("fresh", function()
                return { n = 1 }
            end)
            expect.equal(budgets(), { before[1] - 1, before[2] - 1, before[3] - 1 }, "an update that read the service")
            before = budgets()
            store:UpdateAsync("fresh", function()
                return { n = 2 }
            end)
            expect.equal(budgets(), { before[1], before[2], before[3] - 1 }, "an update on the cache: a write")
        end)
    end)

    spec.test("a request that left a server commits even if the server crashes", function(expect)
        local ran = runInWorld(1, function(world)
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
        expect.equal((ran.backend.read(STORE, "k")), { saved = true })
    end)

    spec.test("a value is serialised at the call: later changes to the table do not reach the key", function(expect)
        local ran = runInWorld(1, function(world)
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
        expect.equal((ran.backend.read(STORE, "set")), { coins = 1 })
        expect.equal((ran.backend.read(STORE, "update")), { coins = 1 })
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
        local ran = runInWorld(1, function(world)
            local a = world.addServer("A")
            world.faults.add({ kind = "committedError", op = "UpdateAsync", count = 1 })
            expect.fails(function()
                a.getDataStore(STORE):UpdateAsync("k", function()
                    return { n = 1 }
                end)
            end)
        end)
        expect.equal((ran.backend.read(STORE, "k")), { n = 1 })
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
