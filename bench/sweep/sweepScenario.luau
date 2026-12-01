-- Runs one scenario for the seeds `first` to `last` against one adapter, in this process, checks
-- every run, and returns the summary with the runs that failed. A run that throws (it did not come
-- to rest, it passed its limits, the bench itself broke) is kept as a failure (`failureOfRun`) and
-- left out of the summary; the other seeds still run.
local AdapterTypes = require("../adapters/AdapterTypes")
local ScenarioTypes = require("../scenarios/ScenarioTypes")
local SweepTypes = require("./SweepTypes")
local failureOfRun = require("./failureOfRun")
local missingCapability = require("../scenarios/missingCapability")
local runSeed = require("./runSeed")
local summariseSeeds = require("./summariseSeeds")

local function sweepScenario(
    scenario: ScenarioTypes.Scenario,
    adapter: AdapterTypes.Adapter,
    first: number,
    last: number,
    options: ScenarioTypes.RunOptions?
): (SweepTypes.ScenarioSummary, { SweepTypes.RunFailure })
    local outcomes: { SweepTypes.SeedOutcome } = {}
    local failures: { SweepTypes.RunFailure } = {}
    if missingCapability(scenario, adapter) == nil then
        for seed = first, last do
            local ok, outcome = pcall(runSeed, scenario, adapter, seed, options)
            if ok then
                table.insert(outcomes, outcome)
            else
                table.insert(failures, failureOfRun(scenario.name, seed, outcome))
            end
        end
    end
    return summariseSeeds(scenario, adapter, outcomes), failures
end

return sweepScenario
