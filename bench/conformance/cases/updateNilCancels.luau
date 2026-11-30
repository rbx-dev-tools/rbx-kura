-- A transform that returns nil cancels the write: the key keeps its value and its update time.
local ConformanceTypes = require("../ConformanceTypes")

local case: ConformanceTypes.Case = {
    name = "a transform that returns nil cancels the write",
    needs = {},
    slow = false,
    run = function(harness, expect)
        local store = harness.store("a")
        local key = harness.key("updateNilCancels")
        store:SetAsync(key, { count = 1 })
        local _, before = store:GetAsync(key)
        harness.wait(2)

        local calls = 0
        local result = store:UpdateAsync(key, function()
            calls += 1
            return nil
        end)
        expect.equal(calls, 1, "the transform ran once")
        expect.equal(result, nil, "a cancelled UpdateAsync returns nil")

        local value, after = store:GetAsync(key)
        expect.equal(value, { count = 1 }, "the value is untouched")
        if before and after then
            expect.equal(after.UpdatedTime, before.UpdatedTime, "UpdatedTime is untouched")
            expect.equal(after.Version, before.Version, "the version is untouched")
        end

        local missing = harness.key("updateNilCancelsMissing")
        store:UpdateAsync(missing, function()
            return nil
        end)
        expect.equal((store:GetAsync(missing)), nil, "a cancelled write creates no key")
    end,
}

return case
