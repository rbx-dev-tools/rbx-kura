-- Runs on the fake, in Lune, every conformance case that can also run on the real service, the way
-- `conformanceCases.spec.luau` does, and returns how each ended. It is what a real run is compared to.
local CloudTypes = require("./CloudTypes")
local conformanceCases = require("../conformance/conformanceCases")
local createExpect = require("../spec/createExpect")
local createFakeHarness = require("../conformance/createFakeHarness")
local runInWorld = require("../spec/runInWorld")

local function runFakeCases(): { CloudTypes.FakeResult }
    local results: { CloudTypes.FakeResult } = {}
    for _, case in conformanceCases do
        if #case.needs == 0 then
            local message: string? = nil
            local ok = xpcall(function()
                runInWorld(1, function(world)
                    case.run(createFakeHarness(world, nil), createExpect())
                end)
            end, function(problem: unknown)
                message = tostring(problem)
            end)
            table.insert(results, { name = case.name, ok = ok, message = message })
        end
    end
    return results
end

return runFakeCases
