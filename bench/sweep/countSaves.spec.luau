local SpecTypes = require("../spec/SpecTypes")
local adapterFactories = require("../adapters/adapterFactories")
local countSaves = require("./countSaves")
local runScenario = require("../scenarios/runScenario")
local scenarioNamed = require("../scenarios/scenarioNamed")

return function(spec: SpecTypes.Spec)
    spec.test("the writes of a run are counted, and the minutes of its sessions measured", function(expect)
        local scenario = scenarioNamed("changeOfServer")
        expect.truthy(scenario ~= nil)
        if scenario == nil then
            return
        end
        local result = runScenario(scenario, adapterFactories.playerdata(), 1)
        local tally = countSaves(result)
        -- The test game acts every one to three seconds: nearly every write carries a change.
        expect.truthy(tally.changed > 0, "writes that carry a change")
        expect.truthy(tally.release > 0, "every departure releases")
        expect.truthy(tally.changed > tally.empty, `{tally.changed} changed, {tally.empty} empty`)
        expect.truthy(tally.sessionMinutes > 1, `{tally.sessionMinutes} minutes`)
    end)
end
