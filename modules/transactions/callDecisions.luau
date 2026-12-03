-- Makes one call to the decision store, again after a wait when it raised, a few times. Yields.
-- Returns whether a call returned: a call that raised may have landed all the same, which is why
-- every call made through here is one that can be made twice.
local Kura = require("./roblox_packages/Kura")
local TransactionFormat = require("./TransactionFormat")
local TransactionTypes = require("./TransactionTypes")
local nextBackoff = Kura.internal.nextBackoff
local safeRun = Kura.internal.safeRun

local function callDecisions(state: TransactionTypes.State, call: () -> ()): boolean
    local services = state.host.services
    for try = 1, TransactionFormat.DECISION_TRIES do
        if safeRun(call) == nil then
            return true
        end
        if try < TransactionFormat.DECISION_TRIES then
            services.tasks.wait(
                nextBackoff(
                    TransactionFormat.DECISION_RETRY_SECONDS,
                    TransactionFormat.DECISION_RETRY_LAST_SECONDS,
                    try,
                    TransactionFormat.DECISION_RETRY_JITTER,
                    services.random.next()
                )
            )
        end
    end
    services.report.count("transactions.decisionUnreachable", 1)
    return false
end

return callDecisions
