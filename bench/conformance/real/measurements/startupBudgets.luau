-- The request budgets a server with no player reports before it sent anything: the size of the
-- start-up burst, as far as the engine tells it. It sends no request.
local RealTypes = require("../RealTypes")
local readBudgets = require("../readBudgets")

local measurement: RealTypes.Measurement = {
    name = "startupBudgets",
    question = "Q5",
    fake = "60 requests of each type per minute for a server with no player, a full minute's worth at the start",
    run = function(context: RealTypes.MeasureContext): RealTypes.Measured
        local budgets = readBudgets(context.engine)
        return {
            reading = `a new server with no player reports GetAsync {budgets.GetAsync}, `
                .. `SetIncrementAsync {budgets.SetIncrementAsync}, UpdateAsync {budgets.UpdateAsync}`,
            fields = { budgets = budgets },
        }
    end,
}

return measurement
