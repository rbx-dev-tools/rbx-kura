-- Every call of the Studio MCP server tools that runs one scenario, in order.
local StudioTypes = require("./StudioTypes")
local describeAction = require("./describeAction")

local function planScenario(scenario: StudioTypes.Scenario, runId: string): { StudioTypes.Call }
    local calls: { StudioTypes.Call } = {}
    for _, action in scenario.plan do
        for _, call in describeAction(action, scenario.name, runId) do
            table.insert(calls, call)
        end
    end
    return calls
end

return planScenario
