-- How the bench of the core and of the baselines (`runScenario`) runs a scenario for the
-- exploration: one seed, one adapter, the scenario's stream given each time. A run breaches what
-- `checkHistory` finds and the adapter's mode states (`isStated`), as `replay` counts it.
local AdapterTypes = require("../adapters/AdapterTypes")
local ExploreTypes = require("./ExploreTypes")
local ScenarioTypes = require("../scenarios/ScenarioTypes")
local SimTypes = require("../sim/SimTypes")
local checkHistory = require("../invariants/checkHistory")
local countInjections = require("./countInjections")
local isStated = require("../scenarios/isStated")
local runScenario = require("../scenarios/runScenario")
local sortedKeys = require("../game/sortedKeys")

local function benchRunWith(
    scenario: ScenarioTypes.Scenario,
    adapter: AdapterTypes.Adapter,
    seed: number,
    options: ScenarioTypes.RunOptions?
): ExploreTypes.RunWith
    return function(random: SimTypes.Prng): ExploreTypes.Verdict
        local runOptions: ScenarioTypes.RunOptions = if options ~= nil then table.clone(options) else {}
        runOptions.scenarioRandom = random
        local result = runScenario(scenario, adapter, seed, runOptions)
        local breached: { [string]: boolean } = {}
        for _, violation in checkHistory(result).violations do
            if isStated(adapter, violation.id) then
                breached[violation.id] = true
            end
        end
        return { breaches = sortedKeys(breached), injections = countInjections(result.world.history) }
    end
end

return benchRunWith
