-- What the server may still send of each request type, as the engine reports it now.
local RealFormat = require("./RealFormat")
local RealTypes = require("./RealTypes")

local function readBudgets(engine: RealTypes.Engine): { [string]: number }
    local budgets: { [string]: number } = {}
    for _, requestType in RealFormat.BUDGET_TYPES do
        budgets[requestType] = engine.budget(requestType)
    end
    return budgets
end

return readBudgets
