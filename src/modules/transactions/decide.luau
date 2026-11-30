-- Asks the decision key of a transaction for a decision and returns the one the key holds: the
-- one asked for when the key was absent, the one already there otherwise (design 11.4, step 2).
-- Yields. Nil when the store could not be reached: the caller then knows nothing.
--
-- Asking for the abort is how a server that meets an undecided transaction makes sure it can
-- never commit, before it touches the record (the rule Silo shows the need for). The decision
-- returned is used for one thing only: as the argument of the resolve write of the caller.
local TransactionTypes = require("./TransactionTypes")
local callDecisions = require("./callDecisions")
local decideTransform = require("./decideTransform")

local function decide(
    state: TransactionTypes.State,
    id: string,
    want: TransactionTypes.DecisionState,
    participants: { string }
): TransactionTypes.DecisionState?
    local services = state.host.services
    local by, at = services.server.jobId, services.clocks.time()
    -- What the last run of the transform saw, in the call that returned: the committed run.
    local held: TransactionTypes.DecisionState? = nil
    local reached = callDecisions(state, function()
        local seen: TransactionTypes.DecisionState? = nil
        state.decisions.update(id, function(stored: unknown): unknown
            local value: unknown, now: TransactionTypes.DecisionState =
                decideTransform(stored, want, participants, by, at)
            seen = now
            return value
        end)
        held = seen
    end)
    if not reached then
        return nil
    end
    return held
end

return decide
