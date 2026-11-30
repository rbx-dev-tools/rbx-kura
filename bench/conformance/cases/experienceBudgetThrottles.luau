-- The experience has a request budget per minute, shared by all its servers. A request over it
-- fails, and the budget comes back with time. An UpdateAsync that commits spends a write.
-- Every read is of another key: a key read twice by one server is served from its cache the second
-- time, which is no request at all.
-- It needs limits small enough to reach: on the real service this would burn the budget of a live
-- experience, so the real harness does not offer the capability.
local ConformanceTypes = require("../ConformanceTypes")

local case: ConformanceTypes.Case = {
    name = "requests over the experience budget fail until it refills",
    needs = { "limits" },
    slow = true,
    run = function(harness, expect)
        local limits = harness.limits
        if limits == nil then
            return
        end
        local key = harness.key("experienceBudgetThrottles")
        -- Several callers, so no single server's own rate is what stops them.
        local callers = 8
        local budget = limits.experienceBase
        local succeeded, failed = 0, 0
        for index = 1, budget + 20 do
            local store = harness.store(`caller{index % callers}`)
            local ok = pcall(function()
                store:GetAsync(harness.key(`experienceBudgetThrottles{index}`))
            end)
            if ok then
                succeeded += 1
            else
                failed += 1
            end
        end
        expect.truthy(failed > 0, "some reads failed once the minute's budget was spent")
        expect.truthy(succeeded >= budget, "the whole budget could be spent")
        expect.truthy(succeeded <= budget + 15, "not much more than the budget went through")

        harness.wait(61)
        local store = harness.store("caller0")
        store:GetAsync(key)

        -- An UpdateAsync that commits draws on the write budget: with the writes spent, it fails
        -- though reads remain.
        local writes = 0
        for index = 1, budget + 20 do
            local ok = pcall(function()
                harness.store(`caller{index % callers}`):SetAsync(key, { count = index })
            end)
            if ok then
                writes += 1
            end
        end
        expect.truthy(writes >= budget - 1 and writes <= budget + 15, "the write budget is its own")
        expect.fails(function()
            harness.store("caller1"):UpdateAsync(key, function()
                return { count = 0 }
            end)
        end, "UpdateAsync with no write budget left")
    end,
}

return case
