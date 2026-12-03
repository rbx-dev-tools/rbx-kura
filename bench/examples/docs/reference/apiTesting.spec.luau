local SpecTypes = require("../../../spec/SpecTypes")
local apiTesting = require("./apiTesting")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("the testing entry of the page runs: memory world, checks and snapshots", function(expect)
        local shown = apiTesting(USER)
        expect.equal(shown.outcome, "Unknown", "the injected failure leaves the save unanswered")
        expect.equal(shown.failures, {})
        local kept = 0
        for path in shown.written do
            expect.truthy(string.sub(path, 1, #"snapshots/coins/") == "snapshots/coins/", path)
            kept += 1
        end
        expect.truthy(kept > 0, "the snapshot files are written")
    end)
end
