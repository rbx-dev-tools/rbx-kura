local SpecTypes = require("../spec/SpecTypes")
local adapterFactories = require("../adapters/adapterFactories")
local checkHistory = require("./checkHistory")
local checkSynthetic = require("../spec/checkSynthetic")
local countViolations = require("../spec/countViolations")
local runScenario = require("../scenarios/runScenario")
local scenarios = require("../scenarios/scenarios")

return function(spec: SpecTypes.Spec)
    spec.test("a record taken from a holder that still served it breaches P3", function(expect)
        local report = checkSynthetic(adapterFactories.naive(), false, function(world)
            world.history.record({ kind = "takenFromLive", server = "A", user = 1001, detail = "B" })
        end)
        expect.equal(countViolations(report, "P3"), 1)
    end)

    spec.test("the run records a takeover when the holder never heard the request", function(expect)
        local taken = 0
        for _, scenario in scenarios do
            if scenario.name == "lostReleaseMessage" then
                for seed = 1, 3 do
                    local report = checkHistory(runScenario(scenario, adapterFactories.profilestore(), seed))
                    taken += countViolations(report, "P3")
                end
            end
        end
        expect.truthy(taken > 0, "P3 in lostReleaseMessage on ProfileStore")
    end)

    spec.test("a holder that released on request was not taken from", function(expect)
        for _, scenario in scenarios do
            if scenario.name == "unnoticedDeparture" then
                local report = checkHistory(runScenario(scenario, adapterFactories.profilestore(), 1))
                expect.equal(countViolations(report, "P3"), 0)
            end
        end
    end)
end
