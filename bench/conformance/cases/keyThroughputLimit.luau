-- One key accepts a limited number of bytes per minute. The write that passes it fails, another key
-- is not affected, and the key accepts writes again a minute later.
-- It needs limits small enough to reach.
local ConformanceTypes = require("../ConformanceTypes")
local numberField = require("../../fakes/numberField")

local case: ConformanceTypes.Case = {
    name = "a key written faster than its throughput limit refuses the write",
    needs = { "limits" },
    slow = true,
    run = function(harness, expect)
        local limits = harness.limits
        if limits == nil then
            return
        end
        local store = harness.store("a")
        local key = harness.key("keyThroughputLimit")
        local chunk = string.rep("x", limits.keyBytesPerMinute // 4)

        local accepted = 0
        for index = 1, 6 do
            local ok = pcall(function()
                store:SetAsync(key, { index = index, blob = chunk })
            end)
            if ok then
                accepted += 1
            end
        end
        expect.equal(accepted, 3, "writes accepted within one minute")
        local value = store:GetAsync(key)
        expect.truthy(numberField(value, "index", 0) == 3, "the refused writes left no trace")

        store:SetAsync(harness.key("keyThroughputLimitOther"), { blob = chunk })

        harness.wait(61)
        store:SetAsync(key, { index = 7, blob = chunk })
    end,
}

return case
