-- Resolves one participant in the memory of its session, once the decision is known (design 11.4,
-- steps 3 and 4), at most once per hold: the steps are never applied twice. Never yields. Returns
-- whether the resolution is in memory; false leaves the transaction stored and its slices
-- reserved, to be tried again (`applyDecision` says when).
local Kura = require("./roblox_packages/Kura")
local TransactionTypes = require("./TransactionTypes")
local applyDecision = require("./applyDecision")
local exhaustiveMatch = Kura.internal.exhaustiveMatch

local function resolveInMemory(
    state: TransactionTypes.State,
    hold: TransactionTypes.Hold,
    decision: TransactionTypes.DecisionState
): boolean
    local phase: TransactionTypes.Phase = hold.phase
    if phase == "asked" or phase == "resolved" then
        return true
    elseif phase == "applying" then
        -- Called back from inside its own steps: they are not done yet.
        return false
    elseif phase == "reserved" or phase == "prepared" then
        return applyDecision(state, hold, decision, true)
    elseif phase == "decided" then
        return applyDecision(state, hold, decision, false)
    end
    return exhaustiveMatch(phase)
end

return resolveInMemory
