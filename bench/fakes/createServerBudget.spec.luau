local DataStoreFormat = require("./DataStoreFormat")
local SpecTypes = require("../spec/SpecTypes")
local createPrng = require("../sim/createPrng")
local createScheduler = require("../sim/createScheduler")
local createServerBudget = require("./createServerBudget")

return function(spec: SpecTypes.Spec)
    spec.test("a server over its rate queues 30 requests and fails the next one", function(expect)
        local scheduler = createScheduler(createPrng(1))
        local budget = createServerBudget(scheduler, DataStoreFormat.LIMITS, function(): number
            return 0
        end)
        local served: { number } = {}
        local failed = 0
        -- With no player the rate is 60 a minute: 60 pass at once, 30 wait, 5 fail.
        for index = 1, 95 do
            scheduler.spawn("A", function()
                local ok = pcall(budget.acquire, "GetAsync", { read = true, write = false })
                if ok then
                    table.insert(served, index)
                else
                    failed += 1
                end
            end)
        end
        scheduler.run(0.001)
        expect.equal(#served, 60, "served at once")
        expect.equal(budget.queued("GetAsync"), 30, "queued")
        expect.equal(failed, 5, "failed at once")
        scheduler.run(10.5)
        expect.equal(#served, 70, "one more a second at 60 a minute")
        scheduler.run(60)
        expect.equal(#served, 90, "the whole queue was served")
        expect.equal(budget.queued("GetAsync"), 0)
    end)

    spec.test("the rate follows the players of the server", function(expect)
        local scheduler = createScheduler(createPrng(1))
        local players = 0
        local budget = createServerBudget(scheduler, DataStoreFormat.LIMITS, function(): number
            return players
        end)
        local served = 0
        scheduler.spawn("A", function()
            for _ = 1, 60 do
                budget.acquire("SetAsync", { read = false, write = true })
            end
            players = 10
            scheduler.sleep(6)
            -- 60 + 40 x 10 a minute for 6 seconds: 46 requests.
            for _ = 1, 46 do
                if
                    pcall(budget.acquire, "SetAsync", { read = false, write = true })
                    and budget.queued("SetAsync") == 0
                then
                    served += 1
                end
            end
        end)
        scheduler.run(6.001)
        expect.equal(served, 46)
    end)

    spec.test("UpdateAsync waits for both a read and a write", function(expect)
        local scheduler = createScheduler(createPrng(1))
        local budget = createServerBudget(scheduler, DataStoreFormat.LIMITS, function(): number
            return 0
        end)
        local done = false
        scheduler.spawn("A", function()
            for _ = 1, 60 do
                budget.acquire("SetAsync", { read = false, write = true })
            end
            budget.acquire("UpdateAsync", { read = true, write = true })
            done = true
        end)
        scheduler.run(0.5)
        expect.equal(done, false, "reads are left but no write")
        scheduler.run(1.1)
        expect.equal(done, true)
    end)
end
