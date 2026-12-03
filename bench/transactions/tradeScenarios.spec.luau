local SpecTypes = require("../spec/SpecTypes")
local TradeTypes = require("./TradeTypes")
local checkTrades = require("./checkTrades")
local runTradeScenario = require("./runTradeScenario")
local tradeScenarios = require("./tradeScenarios")

-- Seeds of each scenario in which the naive transaction is caught: they show that the story
-- reaches the hole and that the checks bite. The module must pass the same seeds.
local CAUGHT: { [string]: { number } } = {
    transactionInterleaved = { 12, 16 },
    sameItemTwoTrades = { 1, 2 },
    frozenCoordinator = { 1, 12 },
    latePrepare = { 1, 2 },
    absentParticipant = { 1, 15 },
    orphanSweep = { 11, 16 },
    prepareFails = { 7, 8 },
    creditDuringPending = { 1, 2 },
    worldCreation = { 1, 7 },
    worldCreationSplit = { 1, 4 },
    worldChest = { 1, 2 },
    worldChestSplit = { 2, 3 },
    groundDrop = { 1, 2 },
    groundDropSplit = { 2, 7 },
    chestFrenzy = { 1, 2 },
    chestFrenzyBatched = { 1, 2 },
    deathDrop = { 2, 3 },
    storeSpan = { 2, 4 },
    tradeSaveFails = { 1, 2 },
    worldPurchase = { 1, 2 },
}

local function violationsOf(scenario: TradeTypes.Scenario, library: TradeTypes.Library, seed: number): { string }
    local found: { string } = {}
    for _, violation in checkTrades(runTradeScenario(scenario, library, seed)).violations do
        table.insert(found, `{violation.id}: {violation.rule}; {violation.detail}`)
    end
    return found
end

return function(spec: SpecTypes.Spec)
    for _, scenario in tradeScenarios do
        local seeds = CAUGHT[scenario.name]
        if seeds ~= nil then
            spec.test(`{scenario.name}: the naive transaction is caught, the module passes`, function(expect)
                for _, seed in seeds do
                    expect.truthy(#violationsOf(scenario, "naive", seed) > 0, `naive, seed {seed}`)
                    expect.equal(violationsOf(scenario, "ours", seed), {}, `ours, seed {seed}`)
                end
            end)
        end
    end

    spec.test("tradeSoup and decisionStoreDown: the module passes", function(expect)
        for _, scenario in tradeScenarios do
            if scenario.name == "tradeSoup" or scenario.name == "decisionStoreDown" then
                expect.equal(violationsOf(scenario, "ours", 1), {}, scenario.name)
            end
        end
    end)

    spec.test("a short shutdown of a server that holds many records: the module passes", function(expect)
        for _, scenario in tradeScenarios do
            if scenario.name == "shutdownBudget20x1" or scenario.name == "shutdownBudget100x10" then
                expect.equal(violationsOf(scenario, "ours", 1), {}, scenario.name)
            end
        end
    end)

    spec.test("every broken variant of the model that concerns transactions has its scenario", function(expect)
        local played: { [string]: boolean } = {}
        for _, scenario in tradeScenarios do
            for _, pattern in scenario.patterns do
                played[pattern] = CAUGHT[scenario.name] ~= nil
            end
        end
        for _, pattern in
            {
                "CommitBeforeAllPrepared",
                "LiftWithoutAbort",
                "RemoveBeforeAcks",
                "PrepareIgnoresOutcome",
                "ReportFromMarker",
                "MergeDuringPending",
            }
        do
            expect.equal(played[pattern], true, pattern)
        end
    end)
end
