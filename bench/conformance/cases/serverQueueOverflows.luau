-- A server over its own request rate queues its requests; the queue has a fixed length, and the
-- request that finds it full fails at once. The queued ones are served as the rate allows.
-- It needs limits small enough to reach.
local ConformanceTypes = require("../ConformanceTypes")

local case: ConformanceTypes.Case = {
    name = "a server over its rate queues requests, and a full queue fails the next one",
    needs = { "limits" },
    slow = true,
    run = function(harness, expect)
        local limits = harness.limits
        if limits == nil then
            return
        end
        local store = harness.store("a")
        local key = harness.key("serverQueueOverflows")
        local burst = limits.serverBase + limits.queueLength + 5
        local succeeded, failed, finished = 0, 0, 0
        for _ = 1, burst do
            harness.spawn(function()
                local ok = pcall(function()
                    store:GetAsync(key)
                end)
                if ok then
                    succeeded += 1
                else
                    failed += 1
                end
                finished += 1
            end)
        end
        harness.wait(1)
        expect.equal(failed, 5, "the requests that found the queue full failed at once")
        expect.truthy(finished < burst, "the queued requests are still waiting")

        local waited = 0
        while finished < burst and waited < 300 do
            harness.wait(5)
            waited += 5
        end
        expect.equal(succeeded, limits.serverBase + limits.queueLength, "every queued request was served")
    end,
}

return case
