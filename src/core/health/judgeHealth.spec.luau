-- The thresholds of the health (requirement A32, design 32.3).
local HealthFormat = require("./HealthFormat")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local judgeHealth = require("./judgeHealth")

return function(spec: SpecTypes.Spec)
    spec.test("one incident is noise, two degrade, five that are half the calls are an outage", function(expect)
        expect.equal(judgeHealth({ calls = 0, incidents = 0, held = false }), "Healthy")
        expect.equal(judgeHealth({ calls = 10, incidents = 1, held = false }), "Healthy")
        expect.equal(judgeHealth({ calls = 10, incidents = HealthFormat.DEGRADED_INCIDENTS, held = false }), "Degraded")
        expect.equal(judgeHealth({ calls = 10, incidents = HealthFormat.OUTAGE_INCIDENTS, held = false }), "Outage")
        expect.equal(judgeHealth({ calls = 5, incidents = 5, held = false }), "Outage")
    end)

    spec.test("five incidents among many calls only degrade", function(expect)
        expect.equal(judgeHealth({ calls = 100, incidents = 5, held = false }), "Degraded")
        expect.equal(judgeHealth({ calls = 100, incidents = 50, held = false }), "Outage")
    end)

    spec.test("a budget that holds the saves back degrades with no incident", function(expect)
        expect.equal(judgeHealth({ calls = 10, incidents = 0, held = true }), "Degraded")
    end)
end
