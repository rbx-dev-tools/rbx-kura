-- Runs one seed of one scenario against one adapter, checks its history, and keeps what the
-- summary of a sweep needs. The scenario must be applicable to the adapter.
local AdapterTypes = require("../adapters/AdapterTypes")
local ScenarioTypes = require("../scenarios/ScenarioTypes")
local SweepTypes = require("./SweepTypes")
local checkHistory = require("../invariants/checkHistory")
local runScenario = require("../scenarios/runScenario")

local function runSeed(
    scenario: ScenarioTypes.Scenario,
    adapter: AdapterTypes.Adapter,
    seed: number,
    options: ScenarioTypes.RunOptions?
): SweepTypes.SeedOutcome
    local started = os.clock()
    local result = runScenario(scenario, adapter, seed, options)
    if not result.applicable then
        error(`scenario {scenario.name} does not apply to {adapter.name}: it has no {result.missing or "?"}`, 0)
    end
    local report = checkHistory(result)
    return {
        scenario = scenario.name,
        seed = seed,
        violations = report.violations,
        metrics = report.metrics,
        seconds = result.seconds,
        steps = result.steps,
        hostSeconds = os.clock() - started,
    }
end

return runSeed
