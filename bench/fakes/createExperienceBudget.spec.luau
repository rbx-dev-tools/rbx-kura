local DataStoreFormat = require("./DataStoreFormat")
local SpecTypes = require("../spec/SpecTypes")
local createExperienceBudget = require("./createExperienceBudget")
local createPrng = require("../sim/createPrng")
local createScheduler = require("../sim/createScheduler")

return function(spec: SpecTypes.Spec)
    spec.test("reads are 300 + 40 a player and writes 300 + 20 a player, per minute", function(expect)
        local scheduler = createScheduler(createPrng(1))
        local budget = createExperienceBudget(scheduler, DataStoreFormat.LIMITS, function(): number
            return 10
        end)
        expect.equal(budget.availableReads(), 700)
        expect.equal(budget.availableWrites(), 500)
    end)

    spec.test("UpdateAsync takes from both, and takes nothing when one is empty", function(expect)
        local scheduler = createScheduler(createPrng(1))
        local budget = createExperienceBudget(scheduler, DataStoreFormat.LIMITS, function(): number
            return 0
        end)
        for _ = 1, 300 do
            expect.equal(budget.take({ read = false, write = true }), nil)
        end
        expect.equal(budget.take({ read = true, write = true }), "write", "the exhausted type is named")
        expect.equal(budget.availableReads(), 300, "the read was not taken")
        expect.equal(budget.take({ read = true, write = false }), nil)
    end)

    spec.test("the budget refills over a minute and never holds more than a minute's worth", function(expect)
        local scheduler = createScheduler(createPrng(1))
        local budget = createExperienceBudget(scheduler, DataStoreFormat.LIMITS, function(): number
            return 0
        end)
        for _ = 1, 300 do
            budget.take({ read = true, write = false })
        end
        scheduler.run(30)
        expect.near(budget.availableReads(), 150, 1e-6)
        scheduler.run(600)
        expect.equal(budget.availableReads(), 300)
    end)
end
