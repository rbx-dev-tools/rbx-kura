-- GetAsync with `UseCache = false` returns what the service holds, whatever this server read a
-- moment before. A plain GetAsync inside the cache window may return the older value or the newer
-- one, so the case only holds the uncached read to an answer; the fake's own spec pins the rest.
local ConformanceTypes = require("../ConformanceTypes")

local case: ConformanceTypes.Case = {
    name = "GetAsync with UseCache = false returns the value the service holds",
    needs = {},
    slow = false,
    run = function(harness, expect)
        local key = harness.key("uncachedReadSeesService")
        local reader, writer = harness.store("a"), harness.store("b")
        local uncached = harness.getOptions(false)

        expect.equal((reader:GetAsync(key, uncached)), nil, "a key never written")

        writer:SetAsync(key, { n = 1 })
        -- Fills the reader's cache with the first value.
        reader:GetAsync(key, uncached)
        reader:GetAsync(key)
        writer:SetAsync(key, { n = 2 })

        local value, info = reader:GetAsync(key, uncached)
        expect.equal(value, { n = 2 }, "the uncached read, right after another write")
        expect.truthy(info, "key info of the uncached read")

        local cached = reader:GetAsync(key, harness.getOptions(true))
        local same = pcall(function()
            expect.equal(cached, { n = 1 })
        end)
        local newer = pcall(function()
            expect.equal(cached, { n = 2 })
        end)
        expect.truthy(same or newer, "a cached read returns one of the two values written")
    end,
}

return case
