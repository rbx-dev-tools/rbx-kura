-- The user ids and the metadata of a key belong to its last write: a transform is shown them, and
-- they are kept only if it returns them. A transform that returns the value alone clears both.
local ConformanceTypes = require("../ConformanceTypes")

-- A made-up user id of the right shape.
local USER_ID = 1234567890
local METADATA: { [string]: unknown } = { origin = "conformance" }

local function count(fields: { [string]: unknown }): number
    local total = 0
    for _ in fields do
        total += 1
    end
    return total
end

local case: ConformanceTypes.Case = {
    name = "a transform that returns no user ids and no metadata clears them",
    needs = {},
    slow = false,
    run = function(harness, expect)
        local store = harness.store("a")
        local key = harness.key("updateClearsUserIds")
        store:SetAsync(key, { count = 1 }, { USER_ID }, harness.setOptions(METADATA))

        local sawUserIds, sawMetadata = -1, -1
        local _, cleared = store:UpdateAsync(key, function(_value, info)
            if info then
                sawUserIds, sawMetadata = #info:GetUserIds(), count(info:GetMetadata())
            end
            return { count = 2 }
        end)
        expect.equal(sawUserIds, 1, "the transform is shown the user ids")
        expect.equal(sawMetadata, 1, "and the metadata")
        expect.truthy(cleared, "key info of the update")
        if cleared then
            expect.equal(#cleared:GetUserIds(), 0, "user ids after a transform that returned none")
            expect.equal(count(cleared:GetMetadata()), 0, "metadata after a transform that returned none")
        end

        local _, kept = store:UpdateAsync(key, function()
            return { count = 3 }, { USER_ID }, METADATA
        end)
        expect.truthy(kept, "key info of the second update")
        if kept then
            expect.equal(kept:GetUserIds(), { USER_ID }, "user ids the transform returned")
            expect.equal(kept:GetMetadata(), METADATA, "metadata the transform returned")
        end
    end,
}

return case
