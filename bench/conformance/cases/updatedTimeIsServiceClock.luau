-- UpdatedTime is stamped by the service, in milliseconds, at the moment of the write.
local ConformanceTypes = require("../ConformanceTypes")

-- The harness can only estimate the service clock on a real server, whose own clock is what it has.
local TOLERANCE_MS = 5000

local case: ConformanceTypes.Case = {
    name = "UpdatedTime is the service clock at the write, in milliseconds",
    needs = {},
    slow = false,
    run = function(harness, expect)
        local store = harness.store("a")
        local key = harness.key("updatedTimeIsServiceClock")

        store:SetAsync(key, { count = 1 })
        local _, first = store:GetAsync(key)
        expect.truthy(first, "key info")
        if first == nil then
            return
        end
        expect.near(first.UpdatedTime, harness.serviceMs(), TOLERANCE_MS, "UpdatedTime of the first write")
        expect.near(first.CreatedTime, first.UpdatedTime, TOLERANCE_MS, "CreatedTime of the first write")

        harness.wait(10)
        local _, second = store:UpdateAsync(key, function()
            return { count = 2 }
        end)
        expect.truthy(second, "key info of the update")
        if second then
            expect.near(second.UpdatedTime, harness.serviceMs(), TOLERANCE_MS, "UpdatedTime of the update")
            expect.truthy(second.UpdatedTime - first.UpdatedTime >= 9000, "ten seconds apart on the service clock")
            expect.equal(second.CreatedTime, first.CreatedTime, "CreatedTime stays")
        end
    end,
}

return case
