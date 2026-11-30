-- Values a data store cannot keep as they are. The real service refuses some and silently changes
-- others (a mixed table loses its string keys, for instance); the fake refuses them all. The case
-- pins what both share: such a value never reads back equal to what was given.
local ConformanceTypes = require("../ConformanceTypes")

local case: ConformanceTypes.Case = {
    name = "a value a data store cannot keep is refused or does not come back as given",
    needs = {},
    slow = false,
    run = function(harness, expect)
        local store = harness.store("a")
        local cyclic: { [string]: unknown } = { name = "loop" }
        cyclic.self = cyclic
        local values: { [string]: unknown } = {
            notANumber = { n = 0 / 0 },
            infinite = { n = math.huge },
            mixed = { 1, 2, name = "mixed" },
            sparse = { [1] = "a", [3] = "c" },
            numericKeys = { [10] = "a", [20] = "b" },
            withFunction = { callback = function() end },
            cyclic = cyclic,
        }
        for name, value in values do
            local key = harness.key(`refuses_{name}`)
            local stored = pcall(function()
                store:SetAsync(key, value)
            end)
            if stored then
                local back = store:GetAsync(key)
                local same = pcall(function()
                    expect.equal(back, value)
                end)
                expect.truthy(not same, `{name} came back exactly as given`)
            end
            local updated = pcall(function()
                store:UpdateAsync(key, function()
                    return value
                end)
            end)
            if updated then
                local back = store:GetAsync(key)
                local same = pcall(function()
                    expect.equal(back, value)
                end)
                expect.truthy(not same, `{name} came back exactly as given from UpdateAsync`)
            end
        end
    end,
}

return case
