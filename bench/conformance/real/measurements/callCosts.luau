-- What each call draws from the request budgets: a read, a write, an UpdateAsync that commits, one
-- that cancels, one whose transform throws, a removal. It also says whether UpdateAsync raises when
-- its transform throws, and with what text. Six requests.
local DataStoreTypes = require("../../../fakes/DataStoreTypes")
local RealTypes = require("../RealTypes")
local measureCall = require("../measureCall")

local function describe(cost: RealTypes.CallCost): string
    return `UpdateAsync {cost.spent.UpdateAsync or 0}, SetIncrementAsync {cost.spent.SetIncrementAsync or 0}, `
        .. `GetAsync {cost.spent.GetAsync or 0}`
end

local measurement: RealTypes.Measurement = {
    name = "callCosts",
    question = "Q4",
    fake = "an UpdateAsync that commits draws 1 UpdateAsync and 1 SetIncrementAsync, one that cancels "
        .. "nothing; a transform that throws cancels without an error",
    run = function(context: RealTypes.MeasureContext): RealTypes.Measured
        local engine, store, key = context.engine, context.store, "callCosts"

        local function update(transform: DataStoreTypes.Transform): RealTypes.CallCost
            return measureCall(engine, function()
                store:UpdateAsync(key, transform)
            end)
        end

        local set = measureCall(engine, function()
            store:SetAsync(key, { n = 1 })
        end)
        local get = measureCall(engine, function()
            store:GetAsync(key)
        end)
        local commit = update(function()
            return { n = 2 }
        end)
        local cancel = update(function()
            return nil
        end)
        local throw = update(function()
            error("the transform failed")
        end)
        local remove = measureCall(engine, function()
            store:RemoveAsync(key)
        end)

        local raised = if throw.ok then "returns without an error" else "raises"
        return {
            reading = `a cancelled UpdateAsync took {describe(cancel)}; a committed one took {describe(commit)}; `
                .. `UpdateAsync {raised} when its transform throws`,
            fields = {
                SetAsync = set,
                GetAsync = get,
                UpdateAsyncCommitted = commit,
                UpdateAsyncCancelled = cancel,
                UpdateAsyncTransformThrows = throw,
                RemoveAsync = remove,
            },
        }
    end,
}

return measurement
