-- A key lists one version per UTC hour: the writes of one hour leave one listed version, their last,
-- and the first write of the next hour opens a new one while the previous hour's last value stays
-- readable. (`Version` itself changes at every write: see `updateTransformsValue`.)
local ConformanceTypes = require("../ConformanceTypes")

local HOUR_MS = 3_600_000

local case: ConformanceTypes.Case = {
    name = "a key keeps one version per UTC hour",
    needs = {},
    -- On the real service this waits for the next UTC hour.
    slow = true,
    run = function(harness, expect)
        local store = harness.store("a")
        local key = harness.key("hourlyVersions")

        -- Start early enough in an hour that three writes fit in it.
        local intoHour = harness.serviceMs() % HOUR_MS
        if intoHour > HOUR_MS - 120_000 then
            harness.wait((HOUR_MS - intoHour) / 1000 + 5)
        end

        store:SetAsync(key, { count = 1 })
        harness.wait(5)
        store:SetAsync(key, { count = 2 })
        harness.wait(5)
        store:UpdateAsync(key, function()
            return { count = 3 }
        end)
        local sameHour = harness.versions(key)
        expect.equal(#sameHour, 1, "versions after three writes in one hour")
        expect.equal(sameHour[1].value, { count = 3 }, "the hour's version holds the last write")

        harness.wait((HOUR_MS - harness.serviceMs() % HOUR_MS) / 1000 + 5)
        store:SetAsync(key, { count = 4 })
        local nextHour = harness.versions(key)
        expect.equal(#nextHour, 2, "versions after a write in the next hour")
        expect.equal(nextHour[1].value, { count = 3 }, "the previous hour's last value is kept")
        expect.equal(nextHour[2].value, { count = 4 }, "the new hour's version")
        expect.truthy(nextHour[1].version ~= nextHour[2].version, "the two versions differ")
    end,
}

return case
