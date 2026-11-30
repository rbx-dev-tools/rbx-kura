-- A write can commit and the call still raise: the caller sees an error, the key holds the value.
-- The server that got the error never saw the answer, so its cache still holds the old value for a
-- few seconds: the case reads the key once that time has passed.
-- Only a fake can make it happen on demand.
local ConformanceTypes = require("../ConformanceTypes")

local case: ConformanceTypes.Case = {
    name = "a call can raise after its write committed",
    needs = { "faults" },
    slow = false,
    run = function(harness, expect)
        local faults = harness.faults
        if faults == nil then
            return
        end
        local store = harness.store("a")
        local key = harness.key("committedWriteThenError")
        store:SetAsync(key, { count = 1 })

        faults.failNext("UpdateAsync", key, "after")
        expect.fails(function()
            store:UpdateAsync(key, function()
                return { count = 2 }
            end)
        end, "UpdateAsync with a committed error")
        harness.wait(5)
        expect.equal((store:GetAsync(key)), { count = 2 }, "the write is on the key all the same")

        faults.failNext("SetAsync", key, "after")
        expect.fails(function()
            store:SetAsync(key, { count = 3 })
        end, "SetAsync with a committed error")
        harness.wait(5)
        expect.equal((store:GetAsync(key)), { count = 3 }, "the write is on the key all the same")
    end,
}

return case
