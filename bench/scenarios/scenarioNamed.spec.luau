local SpecTypes = require("../spec/SpecTypes")
local scenarioNamed = require("./scenarioNamed")
local scenarios = require("./scenarios")

return function(spec: SpecTypes.Spec)
    spec.test("finds every scenario by its name, and nothing for another name", function(expect)
        local seen: { [string]: boolean } = {}
        for _, scenario in scenarios do
            expect.truthy(not seen[scenario.name], `two scenarios are named {scenario.name}`)
            seen[scenario.name] = true
            expect.truthy(scenarioNamed(scenario.name) == scenario, scenario.name)
        end
        expect.equal(scenarioNamed("noSuchScenario"), nil)
    end)
end
