-- Runs the whole conformance suite against the fake data stores. The cases that need small limits
-- get a world built with them; the others run with Roblox's real figures.
local ConformanceTypes = require("./ConformanceTypes")
local DataStoreTypes = require("../fakes/DataStoreTypes")
local SpecTypes = require("../spec/SpecTypes")
local conformanceCases = require("./conformanceCases")
local createFakeHarness = require("./createFakeHarness")
local runInWorld = require("../spec/runInWorld")

local SMALL_LIMITS: DataStoreTypes.Limits = {
    experienceBase = 40,
    experienceReadPerPlayer = 0,
    experienceWritePerPlayer = 0,
    serverBase = 12,
    serverPerPlayer = 0,
    serverStartMinutes = 1,
    serverCapMinutes = 1,
    queueLength = 6,
    keyBytesPerMinute = 4000,
    valueBytes = 100_000,
}

return function(spec: SpecTypes.Spec)
    for _, case in conformanceCases do
        spec.test(case.name, function(expect)
            local wanted: ConformanceTypes.Capability = "limits"
            local limits = if table.find(case.needs, wanted) then SMALL_LIMITS else nil
            runInWorld(1, function(world)
                case.run(createFakeHarness(world, limits), expect)
            end, { limits = limits })
        end)
    end
end
