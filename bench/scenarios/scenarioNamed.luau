-- The scenario of the given name, or nil when there is none: the one lookup of a scenario by the
-- name a command line, a worker request or a spec gives.
local ScenarioTypes = require("./ScenarioTypes")
local scenarios = require("./scenarios")

local byName: { [string]: ScenarioTypes.Scenario } = {}
for _, scenario in scenarios do
    byName[scenario.name] = scenario
end

local function scenarioNamed(name: string): ScenarioTypes.Scenario?
    return byName[name]
end

return scenarioNamed
