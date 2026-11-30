local SpecTypes = require("../spec/SpecTypes")
local SweepFormat = require("./SweepFormat")
local scenarioNamed = require("../scenarios/scenarioNamed")
local scenarios = require("../scenarios/scenarios")

return function(spec: SpecTypes.Spec)
    spec.test("every scenario of the quick tier exists, once", function(expect)
        local seen: { [string]: boolean } = {}
        for _, name in SweepFormat.QUICK_SCENARIOS do
            expect.truthy(not seen[name], `{name} is listed twice`)
            seen[name] = true
            expect.truthy(scenarioNamed(name) ~= nil, `no scenario named {name}`)
        end
        expect.truthy(#SweepFormat.QUICK_SCENARIOS < #scenarios, "the quick tier is a part of the sweep")
    end)
end
