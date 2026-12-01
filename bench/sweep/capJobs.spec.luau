local SpecTypes = require("../spec/SpecTypes")
local capJobs = require("./capJobs")

return function(spec: SpecTypes.Spec)
    spec.test("starts no more workers than the free memory holds at their heap limit", function(expect)
        expect.equal(capJobs(8, 1024, 32000), 8, "room for all")
        expect.equal(capJobs(8, 1024, 4096), 4, "room for four")
        expect.equal(capJobs(8, 1024, 4095), 3, "not quite four")
        expect.equal(capJobs(8, 1024, 100), 1, "always one")
        expect.equal(capJobs(8, 1024, nil), 8, "free memory unknown")
    end)
end
