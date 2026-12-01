local ExpectedBreachFormat = require("./ExpectedBreachFormat")
local SpecTypes = require("../spec/SpecTypes")
local SweepTypes = require("./SweepTypes")
local adapterFactories = require("../adapters/adapterFactories")
local emptyMetrics = require("../invariants/emptyMetrics")
local scenarioNamed = require("../scenarios/scenarioNamed")
local sortedKeys = require("../game/sortedKeys")
local summariseSeeds = require("./summariseSeeds")
local unexpectedBreaches = require("./unexpectedBreaches")

-- The summary of one scenario on one adapter, from seeds that breached the requirements given.
local function summaryOf(adapterName: string, scenarioName: string, breached: { string }): SweepTypes.ScenarioSummary
    local scenario = scenarioNamed(scenarioName)
    if scenario == nil then
        error(`no scenario named {scenarioName}`)
    end
    local outcome: SweepTypes.SeedOutcome = {
        scenario = scenarioName,
        seed = 7,
        violations = {},
        metrics = emptyMetrics(),
        seconds = 1,
        steps = 1,
        hostSeconds = 0,
    }
    for _, id in breached do
        table.insert(outcome.violations, { id = id, rule = "a rule", t = 0, detail = "" })
    end
    return summariseSeeds(scenario, adapterFactories[adapterName](), { outcome })
end

return function(spec: SpecTypes.Spec)
    spec.test("the list names only baselines, and scenarios that exist", function(expect)
        for _, adapterName in sortedKeys(ExpectedBreachFormat.BREACHES) do
            expect.truthy(adapterFactories[adapterName] ~= nil, `no adapter named {adapterName}`)
            expect.truthy(
                string.sub(adapterName, 1, 10) ~= "playerdata",
                `{adapterName} is the core: it expects nothing`
            )
            for _, scenarioName in sortedKeys(ExpectedBreachFormat.BREACHES[adapterName]) do
                expect.truthy(scenarioNamed(scenarioName) ~= nil, `no scenario named {scenarioName}`)
            end
        end
    end)

    spec.test("every breach of the core is unexpected, with its seeds", function(expect)
        local found = unexpectedBreaches("playerdata", { summaryOf("playerdata", "serverCrash", { "T1", "I1" }) })
        expect.equal(found, {
            { scenario = "serverCrash", requirement = "I1", seeds = { 7 } },
            { scenario = "serverCrash", requirement = "T1", seeds = { 7 } },
        })
    end)

    spec.test("a breach the list holds for a baseline is let through, another is not", function(expect)
        -- An entry of the list, whichever it is, and a requirement no scenario of the bench checks.
        local adapterName = sortedKeys(ExpectedBreachFormat.BREACHES)[1]
        expect.truthy(adapterName ~= nil, "the list has an entry")
        local scenarios = ExpectedBreachFormat.BREACHES[adapterName]
        local scenarioName = sortedKeys(scenarios)[1]
        local listed = scenarios[scenarioName][1]
        local found = unexpectedBreaches(adapterName, { summaryOf(adapterName, scenarioName, { listed, "Z9" }) })
        expect.equal(found, { { scenario = scenarioName, requirement = "Z9", seeds = { 7 } } })
    end)

    spec.test("an adapter with no entry and no breach passes", function(expect)
        expect.equal(unexpectedBreaches("playerdata", { summaryOf("playerdata", "serverCrash", {}) }), {})
    end)
end
