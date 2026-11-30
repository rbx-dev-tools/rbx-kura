-- Resolves one participant in the memory of its session, once the decision is known (design 11.4,
-- steps 3 and 4). Never yields. Committed: the steps of the future state are applied, all or
-- nothing, and the next write is asked to record `applied`; aborted: the next write is asked to
-- record `aborted` and the data is left alone, since the prepare never changed it. The steps and
-- the ask are made with no wait between them, so one write carries both.
--
-- Returns false when the steps were refused: the exits are closed (no lease yet, a shutdown) or,
-- which is a defect of the game, an operation no longer accepts what it accepted at the prepare.
-- The transaction then stays stored and its slices reserved; nothing is applied in part and
-- nothing is dropped. It is done at most once per hold: the steps are never applied twice.
local TransactionFormat = require("./TransactionFormat")
local TransactionTypes = require("./TransactionTypes")
local askWrite = require("./askWrite")

local function resolveInMemory(
    state: TransactionTypes.State,
    hold: TransactionTypes.Hold,
    decision: TransactionTypes.DecisionState
): boolean
    if hold.asked then
        return true
    end
    local host, prepared = state.host, hold.prepared
    -- A refusal is counted the first time only: the steps are tried again after every saved write.
    local first = hold.decided == nil
    hold.decided = decision
    if decision == "aborted" then
        askWrite(state, hold.session, nil, { id = prepared.id, outcome = "aborted" })
        hold.asked = true
        return true
    end
    local counterpart: string? = nil
    if #prepared.participants == 2 then
        local one, other = prepared.participants[1], prepared.participants[2]
        counterpart = if one == hold.session.record then other else one
    end
    hold.applying = true
    local tried = host.steps(hold.session, prepared.steps, true, counterpart)
    hold.applying = false
    if not tried.ok then
        local reason = tried.reason or "Refused"
        if first and not TransactionFormat.TRANSIENT_REASONS[reason] then
            host.services.report.count("transactions.stuck", 1)
            host.services.report.warn(
                `transactions: the committed transaction {prepared.id} cannot be applied to {hold.session.record} ({reason})`
            )
        end
        return false
    end
    askWrite(state, hold.session, nil, { id = prepared.id, outcome = "applied" })
    hold.asked = true
    return true
end

return resolveInMemory
