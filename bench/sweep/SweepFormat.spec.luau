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

    spec.test("the quick tier runs the announced restart and the reserve of the budget", function(expect)
        local proven: { [string]: boolean } = {}
        for _, name in SweepFormat.QUICK_SCENARIOS do
            local scenario = scenarioNamed(name)
            local proves: { string } = if scenario ~= nil then scenario.proves else {}
            for _, id in proves do
                proven[id] = true
            end
        end
        -- E8 and E3 have no other end-to-end run in CI: their checks are proven on hand-made
        -- histories only.
        expect.truthy(proven.E8, "a scenario of E8")
        expect.truthy(proven.E3, "a scenario of E3")
    end)
end
