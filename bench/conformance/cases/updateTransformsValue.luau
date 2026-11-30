-- UpdateAsync hands the transform the current value and key info, and stores what it returns.
local ConformanceTypes = require("../ConformanceTypes")

local case: ConformanceTypes.Case = {
    name = "UpdateAsync gives the transform the current value and stores its result",
    needs = {},
    slow = false,
    run = function(harness, expect)
        local store = harness.store("a")
        local key = harness.key("updateTransformsValue")

        local seenFirst: unknown = "unset"
        local seenInfo: unknown = "unset"
        local first, firstInfo = store:UpdateAsync(key, function(value, info)
            seenFirst = value
            seenInfo = info
            return { count = 1 }
        end)
        expect.equal(seenFirst, nil, "the transform sees nil for a key never written")
        expect.equal(seenInfo, nil, "and no key info")
        expect.equal(first, { count = 1 }, "UpdateAsync returns the new value")
        expect.truthy(firstInfo, "and its key info")

        local seenSecond: unknown = nil
        local second, secondInfo = store:UpdateAsync(key, function(value, info)
            seenSecond = value
            expect.truthy(info, "key info of an existing key")
            return { count = 2 }
        end)
        expect.equal(seenSecond, { count = 1 }, "the transform sees the stored value")
        expect.equal(second, { count = 2 })
        expect.equal((store:GetAsync(key)), { count = 2 }, "the key holds the result")
        if firstInfo and secondInfo then
            expect.truthy(secondInfo.UpdatedTime >= firstInfo.UpdatedTime, "UpdatedTime never goes back")
            expect.equal(secondInfo.CreatedTime, firstInfo.CreatedTime, "CreatedTime stays")
            expect.truthy(secondInfo.Version ~= firstInfo.Version, "Version changes at every write")
        end
    end,
}

return case
