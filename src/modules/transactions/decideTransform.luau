-- The one write that decides a transaction (design 11.4, step 2): a compare and set on its
-- decision key. Pure. An absent key takes the decision asked for; a key that holds one keeps it,
-- whoever wrote it. Returns the value to write and the decision the key then holds.
--
-- The value is written again when the key already holds a decision, instead of cancelling the
-- write: the first run of a transform may be given a cached value (requirement P7), and a write
-- that commits is run again on what the service holds, where a cancel would only be an opinion
-- about the cache. So the decision returned is always the one the key held at the commit.
local TransactionTypes = require("./TransactionTypes")
local readDecision = require("./readDecision")

local function decideTransform(
    stored: unknown,
    want: TransactionTypes.DecisionState,
    participants: { string },
    by: string,
    at: number
): (TransactionTypes.Decision, TransactionTypes.DecisionState)
    local held = readDecision(stored)
    if held ~= nil then
        return held, held.state
    end
    local decision: TransactionTypes.Decision = {
        state = want,
        participants = participants,
        acknowledged = {},
        by = by,
        at = at,
    }
    return decision, want
end

return decideTransform
