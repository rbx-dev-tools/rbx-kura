-- Makes one call of the sweep to the decision store, again after a wait when it raised, a few
-- times (requirement T6). Yields, through the wait of the sweep's ports. Returns whether a call
-- returned. A call that raised may have landed all the same: a write whose answer was lost, or an
-- error the service gave after it committed. Every call made through here can be made twice: the
-- read of a decision, its acknowledgement (`acknowledgeTransform` marks what is marked already),
-- and the removal of the key. A tool has no random draw, so the waits are the steps of the
-- coordinator's retries with no jitter: one sweep runs alone.
local Kura = require("./roblox_packages/Kura")
local TransactionFormat = require("./TransactionFormat")
local TransactionTypes = require("./TransactionTypes")
local nextBackoff = Kura.internal.nextBackoff
local safeRun = Kura.internal.safeRun

local function callSweep(ports: TransactionTypes.SweepPorts, call: () -> ()): boolean
    for try = 1, TransactionFormat.DECISION_TRIES do
        if safeRun(call) == nil then
            return true
        end
        if try < TransactionFormat.DECISION_TRIES then
            ports.wait(
                nextBackoff(
                    TransactionFormat.DECISION_RETRY_SECONDS,
                    TransactionFormat.DECISION_RETRY_LAST_SECONDS,
                    try,
                    0,
                    0
                )
            )
        end
    end
    return false
end

return callSweep
