-- The mutants of the transactions module: each one changes one line of `src/modules/transactions`
-- and must make a spec fail. `lune run mutate` applies one at a time (see `.lune/mutate.luau`).
-- `old` is found as plain text and must be there exactly once, so a mutant that no longer matches
-- the code is an error, not a silent pass. `model` names the broken variant of spec/broken the
-- mutant is the Luau form of.
export type Mutant = { file: string, old: string, new: string, model: string? }

local mutants: { Mutant } = {
    -- mergeTransaction
    { file = "mergeTransaction", old = "if resolved[resolve.id] == nil then", new = "if true then" },
    { file = "mergeTransaction", old = "count += 1", new = "count += 0" },
    {
        file = "mergeTransaction",
        old = "if pending ~= nil and pending.id == resolve.id then",
        new = "if pending ~= nil then",
    },
    {
        file = "mergeTransaction",
        old = "if pending ~= nil and pending.id == resolve.id then",
        new = "if false then",
    },
    {
        file = "mergeTransaction",
        old = "elseif prepare ~= nil and pending == nil and resolved[prepare.id] == nil then",
        new = "elseif prepare ~= nil and pending == nil then",
        model = "PrepareIgnoresOutcome",
    },
    {
        file = "mergeTransaction",
        old = "elseif prepare ~= nil and pending == nil and resolved[prepare.id] == nil then",
        new = "elseif prepare ~= nil and resolved[prepare.id] == nil then",
    },
    {
        file = "mergeTransaction",
        old = "elseif prepare ~= nil and pending == nil and resolved[prepare.id] == nil then",
        new = "end if prepare ~= nil and pending == nil and resolved[prepare.id] == nil then",
    },
    {
        file = "mergeTransaction",
        old = "{ outcome = resolve.outcome, n = count }",
        new = '{ outcome = "aborted", n = count }',
    },
    { file = "mergeTransaction", old = "while held > kept do", new = "while held > kept + 1 do" },
    {
        file = "mergeTransaction",
        old = "recorded.n < resolved[oldest].n then",
        new = "recorded.n > resolved[oldest].n then",
    },
    { file = "mergeTransaction", old = "if pending == nil and held == 0 then", new = "if pending == nil then" },
    { file = "mergeTransaction", old = "if pending == nil and held == 0 then", new = "if held == 0 then" },

    -- readZone
    { file = "readZone", old = "highest = math.max(highest, n)", new = "highest = 0" },
    { file = "readZone", old = 'elseif value == "aborted" then', new = "elseif value ~= nil then" },

    -- decideTransform, readDecision, acknowledgeTransform
    { file = "decideTransform", old = "if held ~= nil then", new = "if false then" },
    {
        file = "decideTransform",
        old = "return held, held.state",
        new = "return held, want",
        model = "ReportFromMarker",
    },
    { file = "decideTransform", old = "state = want,", new = 'state = "committed",' },
    { file = "decideTransform", old = "acknowledged = {},", new = "acknowledged = { [participants[1]] = true }," },
    {
        file = "readDecision",
        old = 'if type(record) == "string" and done == true then',
        new = 'if type(record) == "string" then',
    },
    {
        file = "acknowledgeTransform",
        old = "complete = complete and decision.acknowledged[record] == true",
        new = "complete = complete or decision.acknowledged[record] == true",
        model = "RemoveBeforeAcks",
    },
    {
        file = "acknowledgeTransform",
        old = "if table.find(decision.participants, record) ~= nil then",
        new = "if true then",
    },
    {
        file = "acknowledgeTransform",
        old = "decision.acknowledged[record] = true",
        new = "decision.acknowledged[record] = nil",
    },
    { file = "acknowledgeTransform", old = "return nil, false", new = "return nil, true", model = "RemoveBeforeAcks" },

    -- decide, callDecisions, finishDecision
    {
        file = "decide",
        old = "decideTransform(stored, want, participants, by, at)",
        new = 'decideTransform(stored, "committed", participants, by, at)',
        model = "LiftWithoutAbort",
    },
    { file = "decide", old = "held = seen", new = "held = want", model = "ReportFromMarker" },
    { file = "decide", old = "if not reached then", new = "if reached then" },
    { file = "callDecisions", old = "if attempt(call) == nil then", new = "if attempt(call) ~= nil then" },
    {
        file = "callDecisions",
        old = "for try = 1, TransactionFormat.DECISION_TRIES do",
        new = "for try = 1, 1 do",
    },
    {
        file = "finishDecision",
        old = "local complete = all",
        new = "local complete = true",
        model = "RemoveBeforeAcks",
    },
    {
        file = "finishDecision",
        old = "complete = reached and acknowledged",
        new = "complete = reached",
        model = "RemoveBeforeAcks",
    },
    { file = "finishDecision", old = "if complete then", new = "if false then" },
    { file = "finishDecision", old = "acknowledged = seen", new = "acknowledged = false" },

    -- askWrite, resolveInMemory
    { file = "askWrite", old = "pending = held.pending,", new = "pending = nil," },
    { file = "askWrite", old = "prepare = prepare,", new = "prepare = held.prepare or prepare," },
    { file = "resolveInMemory", old = "if hold.asked then", new = "if false then" },
    { file = "resolveInMemory", old = 'if decision == "aborted" then', new = 'if decision == "committed" then' },
    {
        file = "resolveInMemory",
        old = 'askWrite(state, hold.session, nil, { id = prepared.id, outcome = "aborted" })',
        new = 'askWrite(state, hold.session, nil, { id = prepared.id, outcome = "applied" })',
    },
    { file = "resolveInMemory", old = "hold.applying = true", new = "hold.applying = false" },
    {
        file = "resolveInMemory",
        old = "host.steps(hold.session, prepared.steps, true, counterpart)",
        new = "host.steps(hold.session, prepared.steps, false, counterpart)",
    },
    { file = "resolveInMemory", old = "if not tried.ok then", new = "if false then" },
    {
        file = "resolveInMemory",
        old = 'askWrite(state, hold.session, nil, { id = prepared.id, outcome = "applied" })',
        new = 'askWrite(state, hold.session, nil, { id = prepared.id, outcome = "aborted" })',
    },
    {
        file = "resolveInMemory",
        old = "if first and not TransactionFormat.TRANSIENT_REASONS[reason] then",
        new = "if false then",
    },

    -- settleSave
    {
        file = "settleSave",
        old = 'if outcome ~= "Saved" then',
        new = "if false then",
        model = "CommitBeforeAllPrepared",
    },
    {
        file = "settleSave",
        old = "mergeTransaction(seen[zone], save.memory[zone], state.limits.outcomesKept)",
        new = "mergeTransaction(nil, save.memory[zone], state.limits.outcomesKept)",
    },
    { file = "settleSave", old = "if host.isHeld(session) then", new = "if false then" },
    {
        file = "settleSave",
        old = "if resolve ~= nil and key.resolved[resolve.id] ~= nil then",
        new = "if resolve ~= nil then",
    },
    {
        file = "settleSave",
        old = "if resolve ~= nil and key.resolved[resolve.id] ~= nil then",
        new = "if false then",
    },
    { file = "settleSave", old = "            prepare = nil", new = "            prepare = prepare" },
    { file = "settleSave", old = "hold.found = recorded.outcome", new = 'hold.found = "applied"' },
    {
        file = "settleSave",
        old = "        hold.found = recorded.outcome\n        state.holds[session.sessionId] = nil",
        new = "        hold.found = recorded.outcome",
    },
    { file = "settleSave", old = "if run ~= nil and run.finished then", new = "if false then" },
    {
        file = "settleSave",
        old = "elseif run ~= nil and hold.decided ~= nil and not hold.asked and isServing(state, session) then",
        new = "elseif false then",
    },
    {
        file = "settleSave",
        old = 'if hold.asked and hold.decided == "committed" and recorded.outcome ~= "applied" then',
        new = "if false then",
    },

    -- prepareParticipant, resolveParticipant
    {
        file = "prepareParticipant",
        old = 'if host.save(session) ~= "Saved" then',
        new = 'if host.save(session) == "NotOwned" then',
        model = "CommitBeforeAllPrepared",
    },
    {
        file = "prepareParticipant",
        old = "return pending ~= nil and pending.id == hold.prepared.id",
        new = "return true",
    },
    { file = "prepareParticipant", old = "hold.sent = true", new = "hold.sent = false" },
    { file = "prepareParticipant", old = "if not isServing(state, session) then", new = "if false then" },
    {
        file = "resolveParticipant",
        old = "    host.save(hold.session)\n    return hold.found",
        new = '    host.save(hold.session)\n    return if decision == "committed" then "applied" else "aborted"',
        model = "ReportFromMarker",
    },
    {
        file = "resolveParticipant",
        old = "if hold.found ~= nil or not isServing(state, hold.session) then",
        new = "if hold.found ~= nil then",
    },

    -- commitRefusal, awaitDecision
    { file = "commitRefusal", old = "if closing ~= nil and closing() then", new = "if false then" },
    {
        file = "commitRefusal",
        old = "elseif host.services.clocks.clock() - startedAt >= state.limits.abortSeconds then",
        new = "elseif false then",
    },
    { file = "commitRefusal", old = "if not isServing(state, hold.session) then", new = "if false then" },
    { file = "commitRefusal", old = "elseif not host.exitsOpen(hold.session) then", new = "elseif false then" },
    { file = "commitRefusal", old = "if closed ~= nil then", new = "if false then" },
    { file = "awaitDecision", old = "if not run.reported then", new = "if false then" },
    { file = "awaitDecision", old = "if not held then", new = "if false then" },
    {
        file = "awaitDecision",
        old = 'if want == "committed" and commitRefusal(state, run, startedAt) ~= nil then',
        new = "if false then",
    },

    -- runTransaction
    {
        file = "runTransaction",
        old = 'want, why = "aborted", "PrepareFailed"',
        new = 'want, why = "committed", "PrepareFailed"',
        model = "CommitBeforeAllPrepared",
    },
    { file = "runTransaction", old = "        if why ~= nil then", new = "        if false then" },
    { file = "runTransaction", old = 'hold.found = "aborted"', new = 'hold.found = "applied"' },
    {
        file = "runTransaction",
        old = 'if not hold.sent and decision == "aborted" then',
        new = 'if decision == "aborted" then',
    },
    { file = "runTransaction", old = "elseif isServing(state, hold.session) then", new = "elseif false then" },
    { file = "runTransaction", old = "if applied == #run.holds then", new = "if applied > 0 then" },
    { file = "runTransaction", old = "elseif aborted == #run.holds then", new = "elseif aborted > 0 then" },
    {
        file = "runTransaction",
        old = "finishDecision(state, run.id, cleaned, #cleaned == #run.holds)",
        new = "finishDecision(state, run.id, cleaned, true)",
        model = "RemoveBeforeAcks",
    },
    { file = "runTransaction", old = "run.finished = true", new = "run.finished = false" },
    { file = "runTransaction", old = "    state.active -= 1\nend", new = "end" },

    -- startTransaction
    { file = "startTransaction", old = "if closing ~= nil and closing() then", new = "if false then" },
    {
        file = "startTransaction",
        old = "#grouped.participants > state.limits.maxParticipants then",
        new = "false then",
    },
    { file = "startTransaction", old = "if closed ~= nil then", new = "if false then" },
    { file = "startTransaction", old = "elseif not host.exitsOpen(session) then", new = "elseif false then" },
    { file = "startTransaction", old = "state.holds[session.sessionId] ~= nil\n            or ", new = "" },
    {
        file = "startTransaction",
        old = "\n            or readZone(host.zone(session, TransactionFormat.ZONE)).pending ~= nil",
        new = "",
    },
    { file = "startTransaction", old = "if not tried.ok then", new = "if false then" },
    {
        file = "startTransaction",
        old = "host.steps(session, grouped.steps[record], false, nil)",
        new = "host.steps(session, grouped.steps[record], true, nil)",
    },
    {
        file = "startTransaction",
        old = "state.holds[session.sessionId] = hold",
        new = "state.holds[session.sessionId] = nil",
    },
    { file = "startTransaction", old = "slices = slices[index],", new = "slices = {}," },
    { file = "startTransaction", old = "state.active += 1", new = "state.active += 0" },

    -- resolveLoad
    {
        file = "resolveLoad",
        old = 'decide(state, prepared.id, "aborted", prepared.participants)',
        new = '"aborted"',
        model = "LiftWithoutAbort",
    },
    {
        file = "resolveLoad",
        old = 'decide(state, prepared.id, "aborted", prepared.participants)',
        new = 'decide(state, prepared.id, "committed", prepared.participants)',
    },
    {
        file = "resolveLoad",
        old = '        services.report.count("transactions.loadUndecided", 1)\n        return false',
        new = '        services.report.count("transactions.loadUndecided", 1)\n        return true',
    },
    { file = "resolveLoad", old = 'if not resolved and host.save(session) == "Saved" then', new = "if false then" },
    { file = "resolveLoad", old = 'if outcome ~= "Saved" or hold.found == nil then', new = "if false then" },
    {
        file = "resolveLoad",
        old = "finishDecision(state, prepared.id, { session.record }, false)",
        new = "finishDecision(state, prepared.id, { session.record }, true)",
        model = "RemoveBeforeAcks",
    },
    {
        file = "resolveLoad",
        old = "state.holds[session.sessionId] = hold",
        new = "state.holds[session.sessionId] = nil",
    },

    -- createTransactions
    { file = "createTransactions", old = "if hold == nil or hold.applying then", new = "if hold == nil then" },
    {
        file = "createTransactions",
        old = "return slice == nil or table.find(hold.prepared.slices, slice) ~= nil",
        new = "return true",
    },
    {
        file = "createTransactions",
        old = 'return if slice ~= nil and reserved(session, slice) then "Busy" else nil',
        new = "return nil",
    },
    {
        file = "createTransactions",
        old = 'return if slice ~= nil and reserved(session, slice) then "Busy" else nil',
        new = 'return if reserved(session, slice) then "Busy" else nil',
    },
    {
        file = "createTransactions",
        old = "        state.holds[session.sessionId] = nil\n    end)",
        new = "    end)",
    },
    {
        file = "createTransactions",
        old = "while state.active > 0 and waited < TransactionFormat.CLOSE_SECONDS do",
        new = "while false do",
    },
    {
        file = "createTransactions",
        old = "while state.active > 0 and waited < TransactionFormat.CLOSE_SECONDS do",
        new = "while waited < TransactionFormat.CLOSE_SECONDS do",
    },
    {
        file = "createTransactions",
        old = "return mergeTransaction(stored, memory, state.limits.outcomesKept)",
        new = "return mergeTransaction(memory, memory, state.limits.outcomesKept)",
    },

    { file = "isServing", old = "state.host.sessionOf(session.record) == session", new = "state.host.isHeld(session)" },
    {
        file = "runTransaction",
        old = "local found = hold.found",
        new = "local found = resolveParticipant(state, hold, decision)",
    },

    -- outcomeOf, sweepTransaction, groupSteps
    { file = "outcomeOf", old = "return recorded.outcome", new = 'return "applied"' },
    { file = "outcomeOf", old = "if session ~= nil then", new = "if false then" },
    { file = "outcomeOf", old = "if place ~= nil then", new = "if false then" },
    {
        file = "sweepTransaction",
        old = "if pending == nil or pending.id ~= id then",
        new = "if true then",
        model = "RemoveBeforeAcks",
    },
    { file = "sweepTransaction", old = 'elseif reason == "Erased" then', new = "else", model = "RemoveBeforeAcks" },
    {
        file = "sweepTransaction",
        old = "elseif unreached ~= nil or not complete then",
        new = "elseif unreached ~= nil then",
        model = "RemoveBeforeAcks",
    },
    { file = "sweepTransaction", old = "if not decision.acknowledged[record] then", new = "if false then" },
    { file = "sweepTransaction", old = "ports.close(session)", new = "ports.zone(session, TransactionFormat.ZONE)" },
    { file = "sweepTransaction", old = "elseif decision == nil then", new = "elseif false then" },
    {
        file = "groupSteps",
        old = "table.sort(participants)",
        new = "table.sort(participants, function(a, b) return a > b end)",
    },
}

return mutants
