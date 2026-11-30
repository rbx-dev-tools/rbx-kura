-- A call that fails before the service took it writes nothing, and the next call works.
-- Only a fake can make it happen on demand.
local ConformanceTypes = require("../ConformanceTypes")

local case: ConformanceTypes.Case = {
    name = "a call that fails before the write leaves the key untouched",
    needs = { "faults" },
    slow = false,
    run = function(harness, expect)
        local faults = harness.faults
        if faults == nil then
            return
        end
        local store = harness.store("a")
        local key = harness.key("errorBeforeWrite")
        store:SetAsync(key, { count = 1 })
        -- Past the cache: the calls below have to ask the service, which is where they fail.
        harness.wait(5)

        local calls = 0
        faults.failNext("UpdateAsync", key, "before")
        expect.fails(function()
            store:UpdateAsync(key, function()
                calls += 1
                return { count = 2 }
            end)
        end, "UpdateAsync with an error")
        expect.equal(calls, 0, "the transform never ran")
        expect.equal((store:GetAsync(key)), { count = 1 }, "the value is untouched")

        harness.wait(5)
        faults.failNext("GetAsync", key, "before")
        expect.fails(function()
            store:GetAsync(key)
        end, "GetAsync with an error")
        expect.equal((store:GetAsync(key)), { count = 1 }, "the next call works")
    end,
}

return case
