-- How the bench of the transactions module (`runTradeScenario`) runs a scenario for the
-- exploration: one seed, one library, the scenario's stream given each time. A run breaches what
-- `checkTrades` finds, as `lune run transactions -- replay` counts it.
local ExploreTypes = require("./ExploreTypes")
local SimTypes = require("../sim/SimTypes")
local TradeTypes = require("../transactions/TradeTypes")
local checkTrades = require("../transactions/checkTrades")
local countInjections = require("./countInjections")
local runTradeScenario = require("../transactions/runTradeScenario")
local sortedKeys = require("../game/sortedKeys")

local function tradeRunWith(
    scenario: TradeTypes.Scenario,
    library: TradeTypes.Library,
    seed: number
): ExploreTypes.RunWith
    return function(random: SimTypes.Prng): ExploreTypes.Verdict
        local result = runTradeScenario(scenario, library, seed, random)
        local breached: { [string]: boolean } = {}
        for _, violation in checkTrades(result).violations do
            breached[violation.id] = true
        end
        return { breaches = sortedKeys(breached), injections = countInjections(result.world.history) }
    end
end

return tradeRunWith
