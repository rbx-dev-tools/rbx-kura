-- Why a coordinator may not ask for the commit now, or nil when it may (design 11.4, step 2):
-- asked again for every participant just before the decision, which narrows the window of a
-- coordinator that stopped after its prepares. A shutdown, the abort timeout, a session that
-- ended, a lease that is no longer open, a switch that was turned off.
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
        if not isServing(state, hold.session) then
            return "NotLoaded"
        elseif not host.canMoveValue(hold.session) then
            return "NotConfirmed"
        end
        local closed = host.allow(hold.session, state.limits.channel)
        if closed ~= nil then
            return closed
        end
    end
    return nil
end

return commitRefusal
