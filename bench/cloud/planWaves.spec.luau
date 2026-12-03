local CloudFormat = require("./CloudFormat")
local CoreRunFormat = require("../realcore/CoreRunFormat")
local SpecTypes = require("../spec/SpecTypes")
local planWaves = require("./planWaves")

return function(spec: SpecTypes.Spec)
    spec.test("the roles of a run make two waves, every role once and in order", function(expect)
        local waves = planWaves(CoreRunFormat.TASK_ROLES, CoreRunFormat.BARRIER, CloudFormat.TASKS_AT_ONCE)
        expect.equal(waves, { { "A", "B", "C", "D" }, { "E", "F" } })
    end)

    spec.test("a pair that would be cut by the cap moves whole to the next wave", function(expect)
        local partners = { C = "D", D = "C" }
        expect.equal(planWaves({ "A", "B", "C", "D", "E" }, partners, 3), { { "A", "B" }, { "C", "D", "E" } })
    end)

    spec.test("partners apart in the list share the wave of the first of them", function(expect)
        local partners = { A = "D", D = "A" }
        expect.equal(planWaves({ "A", "B", "C", "D" }, partners, 2), { { "A", "D" }, { "B", "C" } })
    end)

    spec.test("no wave is over the cap, whatever the cap", function(expect)
        for cap = 2, 7 do
            local seen: { string } = {}
            for _, wave in planWaves(CoreRunFormat.TASK_ROLES, CoreRunFormat.BARRIER, cap) do
                expect.truthy(#wave >= 1 and #wave <= cap, `cap {cap}`)
                for _, role in wave do
                    local partner = CoreRunFormat.BARRIER[role]
                    expect.truthy(partner == nil or table.find(wave, partner) ~= nil, `cap {cap}, role {role}`)
                end
                table.move(wave, 1, #wave, #seen + 1, seen)
            end
            expect.equal(seen, CoreRunFormat.TASK_ROLES, `cap {cap}`)
        end
    end)

    spec.test("a partner that is not part of the run is not added", function(expect)
        expect.equal(planWaves({ "A" }, CoreRunFormat.BARRIER, 5), { { "A" } })
        expect.equal(planWaves({}, CoreRunFormat.BARRIER, 5), {})
    end)
end
