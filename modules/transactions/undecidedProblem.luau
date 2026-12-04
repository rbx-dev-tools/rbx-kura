-- Why a transaction has no decision this server may use, as the problem its records report (X8):
-- a decision store that cannot be reached leaves the trade unresolved, and Kura asks again; a
-- decision key this build cannot read, or one that names other participants, is left as it is
-- for a person to look at. Never called with a decision: that is no problem.
local Kura = require("./roblox_packages/Kura")
local TransactionTypes = require("./TransactionTypes")
local exhaustiveMatch = Kura.internal.exhaustiveMatch

local function undecidedProblem(id: string, answer: TransactionTypes.Answer?): TransactionTypes.Undecided
    if answer == nil then
        return {
            kind = "TradeUnresolved",
            detail = "the decision store cannot be reached: the outcome is not known yet",
        }
    elseif answer == "unreadable" then
        return {
            kind = "TradeUnreadable",
            detail = `the decision key {id} holds a value this build cannot read, left as it is`,
        }
    elseif answer == "mismatched" then
        return {
            kind = "TradeUnreadable",
            detail = `the decision key {id} holds the decision of other participants, an id used twice; left as it is`,
        }
    elseif answer == "committed" or answer == "aborted" then
        error(`transactions: the decision key {id} holds a decision, which is no problem`, 2)
    end
    return exhaustiveMatch(answer)
end

return undecidedProblem
