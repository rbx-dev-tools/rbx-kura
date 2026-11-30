-- The first capability a scenario needs and the adapter does not have, or nil when it can run.
local AdapterTypes = require("../adapters/AdapterTypes")
local ScenarioTypes = require("./ScenarioTypes")

local function missingCapability(scenario: ScenarioTypes.Scenario, adapter: AdapterTypes.Adapter): string?
    for _, capability in scenario.needs do
        if not adapter.capabilities[capability] then
            return capability
        end
    end
    return nil
end

return missingCapability
