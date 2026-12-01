-- Acknowledges resolved participants in the decision key of their transaction and removes the
-- key once every participant is acknowledged (design 11.4, step 5). Yields. `all` says the caller
-- itself saw every participant resolved by a saved write: the key is then removed at once.
--
-- A key that cannot be reached stays: the sweep finds it (requirement T6). A key removed while a
-- decision is still on its way is created again by that decision; it changes nothing, since every
-- participant holds its outcome and nobody reports from the key.
local TransactionTypes = require("./TransactionTypes")
local acknowledgeTransform = require("./acknowledgeTransform")
local callDecisions = require("./callDecisions")

local function finishDecision(state: TransactionTypes.State, id: string, records: { string }, all: boolean)
    local complete = all
    if not complete then
        if #records == 0 then
            return
        end
        local acknowledged = false
        local reached = callDecisions(state, function()
            local seen = false
            state.decisions.update(id, function(stored: unknown): unknown
                local value, done = acknowledgeTransform(stored, records)
                seen = done
                return value
            end)
            acknowledged = seen
        end)
        complete = reached and acknowledged
    end
    if complete then
        local removed = callDecisions(state, function()
            state.decisions.remove(id)
        end)
        if removed then
            state.host.services.report.count("transactions.decisionRemoved", 1)
        end
    end
end

return finishDecision
