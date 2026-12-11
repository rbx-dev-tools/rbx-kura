-- A call can raise while its write is still on its way, and the write land later, after a newer
-- write of the same server (the "raise and land later" of the TLA+ platform, spec/README.md). An
-- UpdateAsync that lands late runs its transform again on what the key holds then, so an
-- increment is neither lost nor applied over the newer value. Only a fake can make it happen on
-- demand; the case waits out the longest lateness of the fake (`DataStoreFormat.LATENESS`).
local ConformanceTypes = require("../ConformanceTypes")
local numberField = require("../../fakes/numberField")

local case: ConformanceTypes.Case = {
    name = "a call can raise while its write lands later",
    needs = { "faults" },
    slow = false,
    run = function(harness, expect)
        local faults = harness.faults
        if faults == nil then
            return
        end
        local store = harness.store("a")
        local key = harness.key("lateCommitLandsLater")
        local function increment(value: unknown): unknown
            return { count = numberField(value, "count", 0) + 1 }
        end
        store:SetAsync(key, { count = 1 })

        faults.failNext("UpdateAsync", key, "late")
        expect.fails(function()
            store:UpdateAsync(key, increment)
        end, "UpdateAsync with a late commit")
        store:UpdateAsync(key, increment)
        harness.wait(25)
        expect.equal(
            (store:GetAsync(key, harness.getOptions(false))),
            { count = 3 },
            "both increments are on the key, whichever landed first"
        )
    end,
}

return case
