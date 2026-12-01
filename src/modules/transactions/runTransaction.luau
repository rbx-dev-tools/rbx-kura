-- The coordinator of one transaction, from its prepares to its report (design 11.4, steps 1 to
-- 5). Yields; runs in its own thread, and may stop at any line with its server.
--
--   1. prepare   each participant in turn; the first refusal stops the prepares
--   2. decide    commit only when every prepare was saved and every participant may still let
--                value out; abort otherwise. One compare and set on the decision key
--   3. resolve   the decision read is the argument of the resolve write of each participant
--   4. report    from what those writes found or recorded in the participants, never from the
--                decision key: done, failed, or unresolved while the keys cannot say
--   5. finish    the decision key is acknowledged for the participants resolved, and removed when
--                they all are
local TransactionTypes = require("./TransactionTypes")
local awaitDecision = require("./awaitDecision")
local commitRefusal = require("./commitRefusal")
local finishDecision = require("./finishDecision")
local isServing = require("./isServing")
local prepareParticipant = require("./prepareParticipant")
local resolveInMemory = require("./resolveInMemory")
local resolveParticipant = require("./resolveParticipant")

local function runTransaction(state: TransactionTypes.State, run: TransactionTypes.Run)
    local host = state.host
    local services = host.services
    local startedAt = services.clocks.clock()
    local want: TransactionTypes.DecisionState = "committed"
    local why: string? = nil
    for _, hold in run.holds do
        if not prepareParticipant(state, hold) then
            want, why = "aborted", "PrepareFailed"
            break
        end
    end
    if want == "committed" then
        why = commitRefusal(state, run, startedAt)
        if why ~= nil then
            want = "aborted"
        end
    end

    local decision: TransactionTypes.DecisionState? = awaitDecision(state, run, want, startedAt)
    if decision == nil then
        state.active -= 1
        return
    end

    -- Every participant follows in memory in one step, so the game never sees one side alone.
    for _, hold in run.holds do
        if hold.phase == "reserved" and decision == "aborted" then
            -- Its prepare was never sent, so none can land: nothing to write.
            hold.phase, hold.found = "resolved", "aborted"
            if state.holds[hold.session.sessionId] == hold then
                state.holds[hold.session.sessionId] = nil
            end
        elseif isServing(state, hold.session) or host.isHeld(hold.session) then
            -- A session whose release began is still resolved in memory while it is acquired:
            -- the release waits for the reservation (`awaitCollectable`), so its write carries
            -- the outcome and no record leaves this server prepared for a decided transaction.
            -- Nothing more is sent for it (`resolveParticipant`); a release that left before
            -- this is answered without writing, and the next owner resolves the record.
            resolveInMemory(state, hold, decision)
        elseif hold.phase == "prepared" then
            -- Its session ended: the next owner of the record resolves it.
            hold.phase, hold.decision = "decided", decision
        end
    end
    for _, hold in run.holds do
        resolveParticipant(state, hold, decision)
    end
    -- Counted once every write was tried, with no wait before the report: a participant whose
    -- own periodic save carried the resolution meanwhile is counted as well.
    local applied, aborted = 0, 0
    local cleaned: { string } = {}
    for _, hold in run.holds do
        local found = hold.found
        if found ~= nil then
            table.insert(cleaned, hold.session.record)
        end
        if found == "applied" then
            applied += 1
        elseif found == "aborted" then
            aborted += 1
        end
    end

    if not run.reported then
        run.reported = true
        if applied == #run.holds then
            services.report.count("transactions.committed", 1)
            run.control.settle("done", { ok = true, value = nil })
        elseif aborted == #run.holds then
            services.report.count("transactions.aborted", 1)
            run.control.settle("failed", { ok = false, reason = "Aborted", detail = why })
        else
            services.report.count("transactions.unresolved", 1)
            run.control.settle("unresolved", { ok = false, reason = "Unresolved" })
        end
    end
    run.finished = true
    finishDecision(state, run.id, cleaned, #cleaned == #run.holds)
    state.active -= 1
end

return runTransaction
