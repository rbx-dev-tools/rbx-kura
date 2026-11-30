-- Concurrent UpdateAsync calls on one key never lose an update: the transform of the loser is run
-- again on the winner's value.
local ConformanceTypes = require("../ConformanceTypes")
local numberField = require("../../fakes/numberField")

local CALLERS = 4

local case: ConformanceTypes.Case = {
    name = "concurrent UpdateAsync calls rerun their transform instead of losing an update",
    needs = {},
    slow = false,
    run = function(harness, expect)
        local key = harness.key("updateRerunsOnConflict")
        harness.store("a"):SetAsync(key, { count = 0 })

        local finished, calls = 0, 0
        for index = 1, CALLERS do
            harness.spawn(function()
                harness.store(`caller{index}`):UpdateAsync(key, function(value)
                    calls += 1
                    return { count = numberField(value, "count", 0) + 1 }
                end)
                finished += 1
            end)
        end
        local waited = 0
        while finished < CALLERS and waited < 60 do
            harness.wait(0.5)
            waited += 0.5
        end

        expect.equal(finished, CALLERS, "every call returned")
        -- Past the few seconds a server may serve its own last value of the key from its cache.
        harness.wait(5)
        expect.equal((harness.store("a"):GetAsync(key)), { count = CALLERS }, "no update was lost")
        expect.truthy(calls >= CALLERS, "each transform ran at least once")
    end,
}

return case
