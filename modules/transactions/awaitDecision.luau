-- Phase 2 of a coordinator (design 11.4, step 2): asks the decision key for `want` and returns
-- the decision the key holds. Yields. While the store cannot be reached the game is told
-- `unresolved`, each record reports the problem once (X8), the records stay reserved, and the question is asked again later, for as long as
-- this server holds one of them. Nil when it holds none any more: whoever loads them decides.
--
-- A coordinator that asked for the commit and never read the answer may ask for the abort later:
-- a key that holds the commit keeps it, and says so.
local TransactionFormat = require("./TransactionFormat")
local TransactionTypes = require("./TransactionTypes")
local commitRefusal = require("./commitRefusal")
local decide = require("./decide")
local reportHolds = require("./reportHolds")
local undecidedProblem = require("./undecidedProblem")

local function awaitDecision(
    state: TransactionTypes.State,
    run: TransactionTypes.Run,
    first: TransactionTypes.DecisionState,
    startedAt: number
): TransactionTypes.DecisionState?
    local services = state.host.services
    local want: TransactionTypes.DecisionState = first
    while true do
        local answer: TransactionTypes.Answer? = decide(state, run.id, want, run.participants)
        -- A key this build cannot read, or one that holds another transaction's decision, is waited
        -- on as a store it cannot reach: the other's key goes once its participants are resolved.
        if answer == "committed" then
            return "committed"
        elseif answer == "aborted" then
            return "aborted"
        end
        if not run.reported then
            run.reported = true
            services.report.count("transactions.unresolved", 1)
            local undecided = undecidedProblem(run.id, answer)
            local detail = `{undecided.detail}; the records stay reserved, and Kura asks again`
            reportHolds(run.holds, run.id, undecided.kind, detail)
            run.control.settle("unresolved", { ok = false, reason = "Unresolved" })
        end
        services.tasks.wait(TransactionFormat.UNDECIDED_RETRY_SECONDS)
        local held = false
        for _, hold in run.holds do
            held = held or state.holds[hold.session.sessionId] == hold
        end
        if not held then
            return nil
        end
        if want == "committed" and commitRefusal(state, run, startedAt) ~= nil then
            want = "aborted"
        end
    end
end

return awaitDecision
