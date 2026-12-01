local InvariantFormat = require("../invariants/InvariantFormat")
local SpecTypes = require("../spec/SpecTypes")
local SweepTypes = require("./SweepTypes")
local adapterFactories = require("../adapters/adapterFactories")
local asTable = require("../../src/libraries/asTable")
local emptyMetrics = require("../invariants/emptyMetrics")
local scenarioNamed = require("../scenarios/scenarioNamed")
local summariseSeeds = require("./summariseSeeds")

local function outcome(seed: number, loads: number, maxLoadSeconds: number, recognises: boolean): SweepTypes.SeedOutcome
    local metrics = emptyMetrics()
    metrics.loads, metrics.maxLoadSeconds, metrics.recognisesOwnWrite = loads, maxLoadSeconds, recognises
    return {
        scenario = "soup",
        seed = seed,
        violations = {},
        metrics = metrics,
        seconds = 10,
        steps = 100,
        hostSeconds = 0,
    }
end

return function(spec: SpecTypes.Spec)
    local scenario = scenarioNamed("soup")
    if scenario == nil then
        error("no scenario named soup")
    end
    local adapter = adapterFactories.profilestore()

    spec.test("every measure folds into a field of the summary of its type", function(expect)
        local summary = asTable(summariseSeeds(scenario, adapter, {})) or {}
        for _, metric in InvariantFormat.METRICS do
            if metric.fold == "any" then
                expect.equal(type(summary[metric.into]), "boolean", metric.into)
            elseif metric.fold == "sum" or metric.fold == "max" then
                expect.equal(type(summary[metric.into]), "number", metric.into)
            end
        end
    end)

    spec.test("adds up, keeps the largest and the any, whatever the order of the outcomes", function(expect)
        local summary = summariseSeeds(scenario, adapter, {
            outcome(2, 3, 1.5, false),
            outcome(1, 4, 7.25, true),
            outcome(3, 5, 2, false),
        })
        expect.equal(summary.seeds, 3)
        expect.equal(summary.loads, 12, "added up")
        expect.equal(summary.maxLoadSeconds, 7.25, "the largest")
        expect.equal(summary.recognisesOwnWrite, true, "true when any seed's is")
        expect.equal(summary.virtualSeconds, 30)
    end)
end
