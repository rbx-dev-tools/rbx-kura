-- Why a coordinator may not ask for the commit now, or nil when it may (design 11.4, step 2):
-- asked again for every participant just before the decision, which narrows the window of a
-- coordinator that stopped after its prepares. A shutdown of the first instance or of an instance
-- that holds a participant (design 36.8), the abort timeout, a session that ended, a lease that is
-- no longer open.
local TransactionTypes = require("./TransactionTypes")
local isServing = require("./isServing")

local function commitRefusal(state: TransactionTypes.State, run: TransactionTypes.Run, startedAt: number): string?
    local host = state.host
    if host.closing() then
        return "Closing"
    elseif host.services.clocks.clock() - startedAt >= state.limits.abortSeconds then
        return "Timeout"
    end
    for _, hold in run.holds do
        local holder = hold.member.host
        if holder.closing() then
            return "Closing"
        elseif not isServing(holder, hold.session) then
            return "NotLoaded"
        elseif not holder.canMoveValue(hold.session) then
            return "NotConfirmed"
        end
    end
    return nil
end

return commitRefusal
