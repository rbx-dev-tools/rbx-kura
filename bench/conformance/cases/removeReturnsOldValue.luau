-- RemoveAsync returns what the key held; the key then reads as nil, also for a transform.
local ConformanceTypes = require("../ConformanceTypes")

local case: ConformanceTypes.Case = {
    name = "RemoveAsync returns the old value and the key then reads as nil",
    needs = {},
    slow = false,
    run = function(harness, expect)
        local store = harness.store("a")
        local key = harness.key("removeReturnsOldValue")
        store:SetAsync(key, { count = 3 })

        local removed = store:RemoveAsync(key)
        expect.equal(removed, { count = 3 }, "RemoveAsync returns the old value")
        expect.equal((store:GetAsync(key)), nil, "the key reads as nil")

        local seen: unknown = "unset"
        store:UpdateAsync(key, function(value)
            seen = value
            return { count = 1 }
        end)
        expect.equal(seen, nil, "a transform sees nil after a removal")
        expect.equal((store:GetAsync(key)), { count = 1 }, "the key can be written again")
    end,
}

return case
