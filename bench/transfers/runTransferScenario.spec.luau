local SpecTypes = require("../spec/SpecTypes")
local checkTransfers = require("./checkTransfers")
local runTransferScenario = require("./runTransferScenario")
local transferScenarios = require("./transferScenarios")

return function(spec: SpecTypes.Spec)
    spec.test("every scenario comes to rest with no violation, for two seeds", function(expect)
        for _, scenario in transferScenarios do
            for seed = 1, 2 do
                local result = runTransferScenario(scenario, seed)
                local report = checkTransfers(result)
                local first = report.violations[1]
                expect.equal(
                    if first ~= nil then `{first.id}: {first.rule}; {first.detail}` else nil,
                    nil,
                    `{scenario.name}, seed {seed}`
                )
                expect.truthy(result.rested, `{scenario.name}, seed {seed}: at rest`)
                expect.truthy(report.transfers > 0, `{scenario.name}, seed {seed}: transfers were made`)
            end
        end
    end)

    spec.test("the same seed gives the same run", function(expect)
        local scenario = transferScenarios[1]
        local first, second = runTransferScenario(scenario, 11), runTransferScenario(scenario, 11)
        expect.equal(first.steps, second.steps)
        expect.equal(first.seconds, second.seconds)
        expect.equal(#first.world.history.events, #second.world.history.events)
        local other = runTransferScenario(scenario, 12)
        expect.truthy(other.steps ~= first.steps or other.seconds ~= first.seconds, "another seed, another run")
    end)

    spec.test("a story that throws is reported and does not hang the run", function(expect)
        local result = runTransferScenario({
            name = "broken",
            summary = "",
            proves = {},
            run = function(stage)
                stage.node("A")
                error("the story broke", 0)
            end,
        }, 1)
        local report = checkTransfers(result)
        expect.equal(report.violations[1].id, "CHECK")
        expect.truthy(string.find(report.violations[1].detail, "the story broke", 1, true), "its message")
    end)
end
