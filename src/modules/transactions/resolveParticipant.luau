-- Phase 3 for one participant (design 11.4, step 3): resolves it in memory with the decision, and
-- sends the write that carries the resolution. Yields. Returns what a saved write found or
-- recorded in the key for the transaction, or nil when no saved write said: the session is gone,
-- the write failed or its outcome is unknown, the steps could not be applied yet.
local TransactionTypes = require("./TransactionTypes")
local isServing = require("./isServing")
local resolveInMemory = require("./resolveInMemory")

local function resolveParticipant(
    state: TransactionTypes.State,
    hold: TransactionTypes.Hold,
    decision: TransactionTypes.DecisionState
): TransactionTypes.Outcome?
    local host = state.host
    if hold.found ~= nil or not isServing(state, hold.session) then
        return hold.found
    end
    if not resolveInMemory(state, hold, decision) then
        return nil
    end
    -- `settleSave` sets `found` from what this write, when saved, left in the key.
    host.save(hold.session)
    return hold.found
end

return resolveParticipant
