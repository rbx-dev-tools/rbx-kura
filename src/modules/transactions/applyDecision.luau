-- Puts the decision of a transaction into the memory of one participant (design 11.4, steps 3
-- and 4). Never yields. Committed: the steps of the future state are applied, all or nothing,
-- and the next write is asked to record `applied`; aborted: the next write is asked to record
-- `aborted` and the data is left alone, since the prepare never changed it. The steps and the ask
-- are made with no wait between them, so one write carries both.
--
-- The steps of a committed transaction are applied as decided (`host.steps`, "decided"): no
-- plug-in is asked whether value may leave, a read-only switch included, because that exit was
-- decided at the prepare. The reservation kept every other change away from their slices since.
--
-- Returns false when the steps were refused: the lease is not open (no lease yet, a shutdown) or,
-- which is a defect, this build cannot run them any more (an operation it does not declare, one
-- that throws). The transaction then stays stored and its slices reserved; nothing is applied in
-- part and nothing is dropped. `first` says the steps were not tried before: a refusal is counted
-- once. Whatever the host does, the hold leaves "applying": a reservation never ends there.
local PlayerDataTypes = require("../../PlayerDataTypes")
local TransactionFormat = require("./TransactionFormat")
local TransactionTypes = require("./TransactionTypes")
local askWrite = require("./askWrite")
local attempt = require("../../libraries/attempt")
local exhaustiveMatch = require("../../libraries/exhaustiveMatch")

local function applyDecision(
    state: TransactionTypes.State,
    hold: TransactionTypes.Hold,
    decision: TransactionTypes.DecisionState,
    first: boolean
): boolean
    local host, prepared = state.host, hold.prepared
    hold.decision = decision
    if decision == "aborted" then
        askWrite(state, hold.session, nil, { id = prepared.id, outcome = "aborted" })
        hold.phase = "asked"
        return true
    elseif decision == "committed" then
        local counterpart: string? = nil
        if #prepared.participants == 2 then
            local one, other = prepared.participants[1], prepared.participants[2]
            counterpart = if one == hold.session.record then other else one
        end
        local tried: PlayerDataTypes.Tried? = nil
        hold.phase = "applying"
        local thrown = attempt(function()
            tried = host.steps(hold.session, prepared.steps, "decided", counterpart)
        end)
        hold.phase = "decided"
        if tried == nil or not tried.ok then
            local reason = if tried ~= nil then tried.reason or "Refused" else "Raised"
            if first and not TransactionFormat.TRANSIENT_REASONS[reason] then
                local detail = if thrown ~= nil then `{reason}: {thrown}` else reason
                host.services.report.count("transactions.stuck", 1)
                host.services.report.warn(
                    `transactions: the committed transaction {prepared.id} cannot be applied to {hold.session.record} ({detail})`
                )
            end
            return false
        end
        askWrite(state, hold.session, nil, { id = prepared.id, outcome = "applied" })
        hold.phase = "asked"
        return true
    end
    return exhaustiveMatch(decision)
end

return applyDecision
