-- The one write that decides a transaction (design 11.4, step 2): a compare and set on its
-- decision key. Pure. An absent key takes the decision asked for; a key that holds one keeps it,
-- whoever wrote it. Returns the value to write and the decision the key then holds.
--
-- A key that holds a value this build cannot read as a decision is left as it is: nil writes
-- nothing, and the answer is "unreadable". Written over, a commit in a later format would turn
-- into the abort a load asks for, with the other side of the trade applied.
--
-- A decision is adopted only when it names the participants of the asker, in any order. One that
-- names others is the decision of another transaction under the same id (a job id a game's own
-- services repeat, a decision store two games share): it is left as it is, and the answer is
-- "mismatched". Adopted, it would apply or drop this transaction by another one's outcome.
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
): (TransactionTypes.Decision?, TransactionTypes.Answer)
    local held = readDecision(stored)
    if held ~= nil then
        local same = #held.participants == #participants
        for _, name in participants do
            same = same and table.find(held.participants, name) ~= nil
        end
        if not same then
            return nil, "mismatched"
        end
        return held, held.state
    elseif stored ~= nil then
        return nil, "unreadable"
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
