local SimTypes = require("./SimTypes")
local SpecTypes = require("../spec/SpecTypes")
local createPrng = require("./createPrng")
local createScheduler = require("./createScheduler")

-- Ten threads of two servers that each wake three times at the same instants: the order in which
-- they ran is what the seed decides.
local function interleaving(seed: number): string
    local scheduler = createScheduler(createPrng(seed))
    local order: { string } = {}
    for index = 1, 10 do
        scheduler.spawn(if index % 2 == 0 then "A" else "B", function()
            for round = 1, 3 do
                scheduler.sleep(1)
                table.insert(order, `{index}.{round}`)
            end
        end)
    end
    scheduler.run()
    return table.concat(order, " ")
end

return function(spec: SpecTypes.Spec)
    spec.test("time jumps to the next wake and stops at the limit", function(expect)
        local scheduler = createScheduler(createPrng(1))
        local woke: { number } = {}
        scheduler.spawn("A", function()
            scheduler.sleep(5)
            table.insert(woke, scheduler.now())
            scheduler.sleep(3600)
            table.insert(woke, scheduler.now())
        end)
        scheduler.run(100)
        expect.equal(woke, { 5 })
        expect.equal(scheduler.now(), 100)
        scheduler.run()
        expect.equal(woke, { 5, 3605 })
    end)

    spec.test("the same seed gives the same interleaving, another seed another one", function(expect)
        expect.equal(interleaving(3), interleaving(3))
        expect.truthy(interleaving(3) ~= interleaving(4), "seeds 3 and 4 differ")
    end)

    spec.test("a frozen owner stops, the others go on, and it resumes where it stood", function(expect)
        local scheduler = createScheduler(createPrng(1))
        local ticks: { [string]: number } = { A = 0, B = 0 }
        for _, owner in { "A", "B" } do
            scheduler.spawn(owner, function()
                while scheduler.now() < 100 do
                    scheduler.sleep(1)
                    ticks[owner] += 1
                end
            end)
        end
        scheduler.run(10)
        scheduler.freeze("A")
        scheduler.run(50)
        expect.equal(ticks.A, 10, "A while frozen")
        expect.equal(ticks.B, 50, "B meanwhile")
        expect.truthy(scheduler.isFrozen("A"), "isFrozen")
        scheduler.thaw("A")
        scheduler.run(60)
        -- The overdue wake fires at once at 50, then A is back on its own rhythm: ten more by 60.
        expect.equal(ticks.A, 21, "A after the thaw")
    end)

    spec.test("thawed threads resume in an order the seed decides", function(expect)
        local function order(seed: number): string
            local scheduler = createScheduler(createPrng(seed))
            local resumed: { string } = {}
            for index = 1, 8 do
                scheduler.spawn("A", function()
                    scheduler.sleep(index)
                    table.insert(resumed, tostring(index))
                end)
            end
            scheduler.run(0.5)
            scheduler.freeze("A")
            scheduler.run(100)
            scheduler.thaw("A")
            scheduler.run()
            return table.concat(resumed)
        end
        expect.equal(order(5), order(5))
        expect.truthy(order(5) ~= "12345678" or order(6) ~= "12345678", "not always in wake order")
    end)

    spec.test("a killed owner never runs again", function(expect)
        local scheduler = createScheduler(createPrng(1))
        local ticks = 0
        scheduler.spawn("A", function()
            while true do
                scheduler.sleep(1)
                ticks += 1
            end
        end)
        scheduler.run(5)
        scheduler.kill("A")
        scheduler.run(50)
        expect.equal(ticks, 5)
        expect.truthy(scheduler.isDead("A"), "isDead")
    end)

    spec.test("a sleep can belong to another owner than the thread", function(expect)
        local scheduler = createScheduler(createPrng(1))
        local steps: { string } = {}
        scheduler.spawn("A", function()
            scheduler.sleep(1, "service")
            table.insert(steps, `service leg as {scheduler.owner()}`)
            scheduler.sleep(1, "A")
            table.insert(steps, `back as {scheduler.owner()}`)
        end)
        scheduler.freeze("A")
        scheduler.run(10)
        expect.equal(steps, {}, "the start itself is held")
        scheduler.thaw("A")
        scheduler.run(10.5)
        scheduler.freeze("A")
        scheduler.run(20)
        expect.equal(steps, { "service leg as service" }, "the service leg ignores the freeze")
        scheduler.thaw("A")
        scheduler.run()
        expect.equal(steps, { "service leg as service", "back as A" })
    end)

    spec.test("a thread resumed by plain coroutine.resume still wakes from its sleep", function(expect)
        local scheduler = createScheduler(createPrng(1))
        local done = false
        scheduler.spawn("A", function()
            local inner = coroutine.create(function()
                scheduler.sleep(2)
                done = true
            end)
            coroutine.resume(inner)
        end)
        scheduler.run()
        expect.truthy(done, "inner thread finished")
        expect.equal(scheduler.now(), 2)
    end)

    spec.test("a thread that throws is recorded and does not stop the others", function(expect)
        local scheduler = createScheduler(createPrng(1))
        local reached = false
        scheduler.spawn("A", function()
            error("boom")
        end)
        scheduler.spawn("B", function()
            scheduler.sleep(1)
            reached = true
        end)
        scheduler.run()
        local failures: { SimTypes.Failure } = scheduler.failures
        expect.equal(#failures, 1)
        expect.equal(failures[1].owner, "A")
        expect.truthy(string.find(failures[1].message, "boom", 1, true), "message")
        expect.truthy(reached, "B ran")
    end)
end
