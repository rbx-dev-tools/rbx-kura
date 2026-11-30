-- How fast the request budgets of a server with no player come back: read, a few idle seconds,
-- read again. It sends no request, so it says nothing of the rates under load.
local RealFormat = require("../RealFormat")
local RealTypes = require("../RealTypes")
local readBudgets = require("../readBudgets")

local measurement: RealTypes.Measurement = {
    name = "budgetRefill",
    question = "Q5",
    fake = "60 requests of each type come back per minute for a server with no player",
    run = function(context: RealTypes.MeasureContext): RealTypes.Measured
        local engine = context.engine
        local before = readBudgets(engine)
        engine.wait(RealFormat.REFILL_SECONDS)
        local after = readBudgets(engine)

        local parts: { string } = {}
        for _, requestType in RealFormat.BUDGET_TYPES do
            table.insert(parts, `{requestType} {before[requestType]} to {after[requestType]}`)
        end
        return {
            reading = `over {RealFormat.REFILL_SECONDS} idle seconds: {table.concat(parts, ", ")}`,
            fields = { before = before, after = after, seconds = RealFormat.REFILL_SECONDS },
        }
    end,
}

return measurement
