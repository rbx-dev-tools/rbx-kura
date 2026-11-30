local InvariantFormat = require("./InvariantFormat")
local SpecTypes = require("../spec/SpecTypes")
local adapterFactories = require("../adapters/adapterFactories")
local asTable = require("../../src/libraries/asTable")
local checkHistory = require("./checkHistory")
local emptyMetrics = require("./emptyMetrics")
local runScenario = require("../scenarios/runScenario")
local scenarioNamed = require("../scenarios/scenarioNamed")
local sortedKeys = require("../game/sortedKeys")

-- The names of the fields of a table, sorted.
local function fieldsOf(value: unknown): { string }
    local names: { string } = {}
    for _, key in sortedKeys(asTable(value) or {}) do
        table.insert(names, tostring(key))
    end
    return names
end

return function(spec: SpecTypes.Spec)
    spec.test("the list of the measures is the measures of a real report, each once", function(expect)
        local listed: { string } = {}
        for _, metric in InvariantFormat.METRICS do
            expect.truthy(table.find(listed, metric.name) == nil, `{metric.name} is listed twice`)
            table.insert(listed, metric.name)
        end
        table.sort(listed)
        local scenario = scenarioNamed("changeOfServer")
        expect.truthy(scenario ~= nil, "a scenario to run")
        if scenario ~= nil then
            local report = checkHistory(runScenario(scenario, adapterFactories.profilestore(), 1))
            expect.equal(listed, fieldsOf(report.metrics), "the measures of a report")
        end
        expect.equal(listed, fieldsOf(emptyMetrics()), "the measures of an empty report")
    end)

    spec.test("each measure has the type its fold reads", function(expect)
        local metrics = asTable(emptyMetrics()) or {}
        for _, metric in InvariantFormat.METRICS do
            local value = metrics[metric.name]
            local wanted = if metric.fold == "list" then "table" elseif metric.fold == "any" then "boolean" else "number"
            expect.equal(type(value), wanted, metric.name)
        end
    end)
end
