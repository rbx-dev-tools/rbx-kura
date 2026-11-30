local SpecTypes = require("../spec/SpecTypes")
local adapterFactories = require("../adapters/adapterFactories")
local formatHistory = require("./formatHistory")
local missingCapability = require("./missingCapability")
local runScenario = require("./runScenario")
local scenarioNamed = require("./scenarioNamed")
local scenarios = require("./scenarios")

local function historyOf(name: string, adapter: string, seed: number): string
    local scenario = scenarioNamed(name)
    if scenario == nil then
        error(`no scenario named {name}`)
    end
    return formatHistory(runScenario(scenario, adapterFactories[adapter](), seed))
end

return function(spec: SpecTypes.Spec)
    spec.test("the same seed gives the same history, byte for byte", function(expect)
        for _, name in { "soup", "frozenServer", "repeatedSaveFailures" } do
            local first = historyOf(name, "profilestore", 7)
            local second = historyOf(name, "profilestore", 7)
            expect.truthy(#first > 10000, `{name} recorded a history`)
            expect.truthy(first == second, `{name}: two runs of seed 7 differ`)
        end
    end)

    spec.test("another seed gives another history", function(expect)
        expect.truthy(historyOf("soup", "profilestore", 7) ~= historyOf("soup", "profilestore", 8), "seeds 7 and 8")
    end)

    spec.test("the naive adapter replays exactly too", function(expect)
        expect.truthy(historyOf("soup", "naive", 3) == historyOf("soup", "naive", 3), "two runs of seed 3 differ")
    end)

    spec.test("a scenario is not run on a library that lacks a capability it needs", function(expect)
        local profilestore, modules = adapterFactories.profilestore(), adapterFactories["naive-modules"]()
        for _, scenario in scenarios do
            local missing = missingCapability(scenario, profilestore)
            if missing ~= nil then
                local result = runScenario(scenario, profilestore, 1)
                expect.equal(result.applicable, false, scenario.name)
                expect.equal(result.missing, missing, scenario.name)
            end
            if missingCapability(scenario, modules) == nil then
                expect.equal(runScenario(scenario, modules, 1).applicable, true, scenario.name)
            end
        end
    end)

    spec.test("scenario names are unique and every scenario says what it proves", function(expect)
        local seen: { [string]: boolean } = {}
        for _, scenario in scenarios do
            expect.truthy(not seen[scenario.name], scenario.name)
            seen[scenario.name] = true
            expect.truthy(#scenario.proves > 0 and #scenario.summary > 0, scenario.name)
        end
    end)
end
