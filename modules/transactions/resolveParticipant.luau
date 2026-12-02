-- Phase 3 for one participant (design 11.4, step 3): resolves it in memory with the decision, and
-- sends the write that carries the resolution. Yields. What the write found or recorded in the
-- key is read by `settleSave`, into `hold.found`; it stays nil when no saved write said: the
-- session is gone or leaving, the write failed or its outcome is unknown, the steps could not be
-- applied yet.
local TransactionTypes = require("./TransactionTypes")
local isServing = require("./isServing")
local resolveInMemory = require("./resolveInMemory")

local function resolveParticipant(
    state: TransactionTypes.State,
    hold: TransactionTypes.Hold,
    decision: TransactionTypes.DecisionState
)
    if hold.phase == "resolved" or not isServing(state, hold.session) then
        return
    end
    if resolveInMemory(state, hold, decision) then
        state.host.saveAsync(hold.session)
    end
end

return resolveParticipant
