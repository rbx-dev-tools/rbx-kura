-- Runs one data store call and says what it drew from the request budgets, how long it took and
-- the error it raised, if any.
local RealFormat = require("./RealFormat")
local RealTypes = require("./RealTypes")
local readBudgets = require("./readBudgets")

local function measureCall(engine: RealTypes.Engine, call: () -> ()): RealTypes.CallCost
    local before = readBudgets(engine)
    local started = engine.clock()
    local message: string? = nil
    local ok = xpcall(call, function(problem: unknown)
        message = string.sub(tostring(problem), 1, RealFormat.MESSAGE_LENGTH)
    end)
    local seconds = engine.clock() - started
    local after = readBudgets(engine)

    local spent: { [string]: number } = {}
    for requestType, budget in before do
        spent[requestType] = budget - (after[requestType] or budget)
    end
    return {
        ok = ok,
        error = message,
        seconds = math.floor(seconds * 1000 + 0.5) / 1000,
        spent = spent,
    }
end

return measureCall
