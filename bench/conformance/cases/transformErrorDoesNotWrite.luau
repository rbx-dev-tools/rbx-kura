-- A transform that throws writes nothing. Whether UpdateAsync then raises is left open: the fake
-- follows what KeepBlox's bench measured (no error), and the case only pins what matters.
local ConformanceTypes = require("../ConformanceTypes")

local case: ConformanceTypes.Case = {
    name = "a transform that throws writes nothing",
    needs = {},
    slow = false,
    run = function(harness, expect)
        local store = harness.store("a")
        local key = harness.key("transformErrorDoesNotWrite")
        store:SetAsync(key, { count = 1 })

        pcall(function()
            store:UpdateAsync(key, function()
                error("the transform failed")
            end)
        end)
        expect.equal((store:GetAsync(key)), { count = 1 }, "the value is untouched")
    end,
}

return case
