-- Whether an UpdateAsync whose transform is run again draws on the request budget again.
--
-- A conflict needs a write to land between the read and the write of one call. The transform holds
-- the call open by burning a second and a half on its first run, while the runner writes the key
-- from outside the server about once a second. The same call on a key nobody else writes is the
-- control: same length, one run.
local RealFormat = require("../RealFormat")
local RealTypes = require("../RealTypes")
local awaitOutside = require("../awaitOutside")
local measureCall = require("../measureCall")
local numberField = require("../../../fakes/numberField")

local ATTEMPTS = 3

local function heldUpdate(context: RealTypes.MeasureContext, key: string): (RealTypes.CallCost, number)
    local engine = context.engine
    local runs = 0
    local cost = measureCall(engine, function()
        context.store:UpdateAsync(key, function(value: unknown)
            runs += 1
            if runs == 1 then
                engine.spin(RealFormat.SPIN_SECONDS)
            end
            return { n = numberField(value, "n", 0), held = true }
        end)
    end)
    return cost, runs
end

local measurement: RealTypes.Measurement = {
    name = "rerunCost",
    question = "Q1",
    fake = "a transform run again costs nothing more: the budgets are drawn once, when the first write is sent",
    run = function(context: RealTypes.MeasureContext): RealTypes.Measured
        if awaitOutside(context, RealFormat.OUTSIDE_CONTENDED_KEY) == nil then
            return { skipped = true, reading = "no write from outside the server was seen", fields = {} }
        end
        local control, controlRuns = heldUpdate(context, "rerunControl")

        local contended, runs, attempts = control, 0, 0
        while attempts < ATTEMPTS and runs < 2 do
            attempts += 1
            contended, runs = heldUpdate(context, RealFormat.OUTSIDE_CONTENDED_KEY)
        end

        local fields: { [string]: unknown } = {
            control = { runs = controlRuns, cost = control },
            contended = { runs = runs, cost = contended, attempts = attempts },
        }
        if runs < 2 then
            return { reading = `no transform was run again in {attempts} calls: inconclusive`, fields = fields }
        end
        local once = control.spent.UpdateAsync or 0
        local again = contended.spent.UpdateAsync or 0
        local verdict = if again > once then "the rerun drew on the budget again" else "the rerun cost nothing more"
        return {
            reading = `a call whose transform ran {runs} times took {again} from the UpdateAsync budget, `
                .. `a call that ran it once took {once}: {verdict}`,
            fields = fields,
        }
    end,
}

return measurement
